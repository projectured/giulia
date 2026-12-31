# Design decisions

> **Kind:** decision · **For:** developer · **Status:** current · **Stands on:** [accepted-requirements.md](../requirement/accepted-requirements.md)

This document says why Giulia is built in this way, and which other way was rejected. Each decision names its
state, who decided it, and the probe or the test that shows its claim.

A decision is `built`, or `planned` with a link to its plan. "The owner" stands only where the owner gave
the decision or agreed to it. Each other decision is a proposal of an agent, in a plan that the owner
approved.

## 1. A subset of Julia, with the same result

**Built. The syntax: the owner. The same result: a proposal, in use. One way: the owner, 2026-12-18.** Giulia takes the syntax of Julia. It can
reject a Julia program, but a Julia program that it accepts gives the result that stock Julia gives. The compatibility goes one way, as
[GR-JULIA-PROGRAMS](../requirement/accepted-requirements.md#gr-julia-programs) says: a program of Giulia can use names that stock Julia does not have.

- **Why:** agents write Julia well, existing code can move one function at a time, and stock Julia checks the
  compiler. The comparison found two faults that the example did not show.
- **Rejected:** a new syntax, because agents have no examples of it. Equal syntax with another meaning,
  because an agent then makes errors that nobody sees.
- **Cost:** the language can not correct a rule of Julia. It can only forbid its use.
- **The exceptions** stand in one list, [the differences from Julia](../package/compiler/language.md#the-differences-from-julia), each with the decision that accepted it. A difference that is not in this list is a fault. A row with
  "no decision yet" is known, and nobody accepted it.
- **Later:** when the editor runs in Giulia, the owner decides whether this rule stays ([the system needs no Julia](../../plan/pending/the-system-needs-no-julia.md)).

## 2. The program is in a database

**Built. The owner.** A store holds contents, programs and branches. A program is the difference from its
parent. An edit adds rows and moves one branch. Each name is stored once, in the thing that has it, and a use holds the number of the thing
that it means. This too is a decision of the **owner**.

- **Why:** an edit of one agent can not change what another agent uses, and each version stays until nobody
  needs it.
- **Rejected:** text files with a folder for each agent. The system would have to find out from the files
  what changed.
- **Why the numbers:** a rename compiles nothing, and a merge can not change the meaning of a call.
- **Shown by:** a model with 105,583 random edits and merges, [bound-database-edits.jl](../../probe/bound-database-edits.jl), and
  [BinderTest.jl](../../test/BinderTest.jl) and [MergeTest.jl](../../test/MergeTest.jl) with the real commands.

## 3. A call goes through a table

**Built. A proposal.** Each definition has a slot with a number that never changes. The machine code of a
function calls another one through the program table, at the number of its slot. The code holds no address.

- **Why:** the same bytes serve each program, so all processes share one file of code. An update writes one
  entry.
- **Rejected:** a direct call. The code then depends on the place of each callee, so each version needs its
  own copy.
- **Cost:** code like that of a compiler takes 2.1 to 2.2 times the time of Julia. Decision 18 removes most of
  this.
- **Shown by:** [code-chain.jl](../../probe/code-chain.jl), [code-block.jl](../../probe/code-block.jl) for
  constants and jump tables, and [call-speed.jl](../../probe/call-speed.jl) for the cost.

## 4. The key of machine code is the hash of its only input

**Built. A proposal.** The step that makes machine code gets one object and nothing else, and the hash of this object is the
key. Decision 29 says what the object is.

- **Why:** the key can not forget a fact that the code depends on.
- **Rejected:** a key from a written list of dependencies. The first such list forgot the layout of a
  result.

## 5. The compiler records what it reads

**Built in [compiler/](../../compiler/). The server in the language keeps the records in its store**
([decision 69](#69-the-store-keeps-all-answers-of-the-compiler)), by
[the-compiler-compiles-itself.md](../../plan/pending/the-compiler-compiles-itself.md). **A proposal, after a
question of the owner.** The compiler is a set of questions. Each one gets its facts
through one function, which writes down what was read. An answer fits a program when each recorded question
has the same answer there.

- **Why:** decision 4 makes machine code safe. This decision does the same for types, for tests, and for an
  edit of the compiler itself. A function without global state has no other way to read a fact.
- **Rejected:** the live cells of projectured. A cell has one current value in the memory of one process, and
  here many versions need answers at the same time.
- **Shown by:** [QuestionTest.jl](../../test/QuestionTest.jl). It gives the table of costs without a written
  rule. After 50,000 random edits of a program and of the compiler, each answer and each record was equal to a new one.

## 6. After an edit, mark first and then go up

**Built in [compiler/](../../compiler/), and for a program in the store of the server in the language. A proposal.** The system marks all that reads the edit. Then it computes from
the edit upwards and stops at equal answers. It checks a marked question before it uses the old answer.

- **Why:** the time follows the edit, and not the size of the program.
- **One layer after the other: a proposal.** The questions have three layers: those before the cycles of calls
  ([decision 118](#118-the-cycles-of-calls-are-data-and-a-summary-reads-the-summaries-of-the-methods-that-its-method-calls)), the cycles, and
  those that can read the cycles. No question reads one of a later layer. The system marks and answers a layer before it marks the next one, and
  the marks of a layer start at the questions with a changed answer. Each method reads the cycles, so marks without layers reach each method of
  the program. An edit of an older program of 10,000 functions then read all of these questions from the store. **Rejected:** no marks in the
  last layer. A question there can be computed before an answer that it reads, and then again.
- **Rejected:** a check from the tests down, which needs 45 to 128 ms with 10,000 functions. The way up
  without marks, which gave a wrong answer in 12,625 of 200,000 random edits.
- **Shown by:** [check-from-edit.jl](../../probe/check-from-edit.jl).

## 7. A holder exists for what it prepared

**Built in the server in the language**, by the same plan. The server is the holder that loaded LLVM and SQLite, and each request and each
compile process is a copy of it. A holder of a branch keeps a program
([decision 94](#94-a-holder-keeps-the-newest-program-of-a-branch)). No holder waits for the tests: the design of step 6 of the plan measured
that it saves 0.1 ms of 0.3 ms. **The owner**, who asked for the idea and agreed to this form. A holder is a
process that loaded libraries, or made a state, and then waits. A task is a copy of a holder. One holder
serves all versions that its preparation fits.

- **Why:** a copy shares all memory that it does not write, it starts in less than 1 ms, and its crash ends
  only itself.
- **Rejected:** a holder for each version, as in CompilerServer.jl. The code and the tables are in files, so a
  new process of any version needs 0.1 MB of its own.
- **The first holder of this kind** is [decision 94](#94-a-holder-keeps-the-newest-program-of-a-branch): it prepared the newest program of a branch.
- **Shown by:** [start-process.c](../../probe/start-process.c).

## 8. The fault report runs the test again

**Built** as the command `giulia explain`. **The owner**, who agreed to it. After a test fails, the system runs it again
with code that tells each call, and compares it with the last version that passed. There is no
debugger and no table of line numbers. A place in the code is the text of an expression. Decision 38 has the way.

- **Why:** an agent needs values and not a place to stop. Normal code pays nothing.
- **Rejected:** debug information in the machine code. It answers where the program is, and not which value
  is wrong.
- **Limit:** a test that reads a clock or calls C can do something else in the second run. The report says this. [Decision 61](#61-each-test-is-deterministic) plans tests that can not differ.
- **Shown by:** [ExplanationTest.jl](../../test/ExplanationTest.jl).

## 9. A library is a definition

**Built in [compiler/](../../compiler/). The owner**, who agreed to it. A C library is a constant with its name, and the
hash of its file is part of the code of each C function (decision 35). An agent can declare that a C function depends only
on its arguments. Only then is the result of a test that calls it kept.

- **Why:** a new version of a library repeats the work that used it, and nothing else.
- **The form of the declaration, built, a proposal:** a constant with the names of the library and of the function, such as
  `const LIBC_strlen_is_pure = true`. It is valid Julia, and it needs no new syntax. The text of the C function's code has
  it, so a result that was kept with the declaration does not hold without it.
- **Planned, the owner (2026-12-18):** the declaration becomes data of its own kind in the store, and a part of the program. It has branches, a merge
  carries it, `save` writes it into git, and an older program does not have it. It holds by the number of the constant of the library, so a new name of
  the library keeps it. The constant holds by its name, so a new name of the library ends it, and a wrong name gives no error. The form in which an agent
  writes the declaration is open: a command of its own, or a text.
- **Rejected by the choice of the owner:** one declaration for the whole store, as the version of a library. A wrong declaration would then change the
  results of all branches, and a load into another store would lose it.
- **Rejected:** no kept result for each test that calls C. Most tests of an editor would then run each time.
- **A test that reaches a C function without this declaration has an error and does not run,** unless it declares `outside_effect`
  ([decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)).
- **Shown by:** [LanguageServerTest.jl](../../test/LanguageServerTest.jl). It builds a library again and changes no
  definition. Only the test that used the library runs.

## 10. The compiler is written in Giulia, and Julia runs it first

**In part**, in [the-compiler-compiles-itself.md](../../plan/pending/the-compiler-compiles-itself.md). **The owner.** The
compiler is in the language that it compiles, so stock Julia can run it. Julia does this one time, when it builds the
package. This run compiles the compiler, and all other work uses the machine code that it gave. This code
compiles the same source to the same bytes. The server that agents use is a program of the language too, and a clone starts it from a seed without Julia
([decision 81](#81-a-seed-is-the-code-of-a-server-with-the-slots-of-the-store-that-wrote-it)). The server in Julia serves only the tests and the comparisons.

- **Why:** the system gets its own cycle, and the way through Julia stays as a check.
- **The server in Julia calls the machine code in its own process** (a proposal). So each test of the compiler and of the server
  is a test of this code, and a test can read the records of the compiler.
- **Shown by:** the kind `compiler` of [comparison/](../../comparison/compare.jl).
- **Agents use the server in the language although it does not hold each limit of the measures.** The owner, 2026-12-22. In the first comparison with agents,
  in a small program, 95 % of the time was the model.
- **Rejected:** agents use the server in Julia until the other one holds each limit. A person then needs Julia for this time, and the work with the
  server in the language, which finds its faults, starts later.
- **Rejected:** a second compiler in Julia beside it (a proposal). Each feature of the language then needs two
  implementations, and the store of the bound database needs the reader and the printer of this one.
- **Rejected:** Rust or C++. Then no edit of the compiler has the cycle of Giulia. Also a process of its own for the compiler
  now, with texts as requests: the tests could then not read the records, and the server in Giulia decides this form.
- **Limit:** a crash of the compiler ends the server in Julia. The server in Giulia has processes of their own for this work.

## 11. No global state, and no macros for now

**Built for both. Global state: the owner, as a probable rule.** A function reads its arguments and calls functions.
The value of a constant never changes ([decision 266](#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it)), and there are scoped values (decision 48). **Macros are planned**: a program can hold them, but none runs yet
([decision 273](#273-a-macro-is-a-function-whose-name-starts-with--and-a-call-of-a-macro-is-a-thing)). The plan is
[the-macros-are-a-program-of-their-own.md](../../plan/pending/the-macros-are-a-program-of-their-own.md). **The owner**
decided their form: the macros are a program of their own, and each main program names its version. A macro runs code
from that program, and reads only what agents wrote in the main program.

- **Why:** a record of what was read is complete only when there is no hidden place to read from. A macro
  runs code in the compiler and makes definitions that nobody wrote.
- **Why a program of their own:** no macro can then need the result of a macro of the same program. So there is no
  circle, and the compiler gets a plain program. The result of a macro call has a record, as each answer of decision 5.
- **Rejected:** macros in the program that uses them. Each macro must then state for which functions it makes methods.
  Without this, a macro that calls a function must wait for each macro that can add a method to it.
- **One database:** it holds both programs and the code that macros make. A function that both programs use is one thing,
  and each version of it is stored once.
- **Cost:** after a fix of such a function, the macro program lists the old version until an agent takes the new one. In
  projectured, this concerns at most 36 of the 197 functions that its macros run.
- **A field that a macro adds** is a thing of the macro program, with one number. All structs that get the field share it.
  **The owner** agreed to this. Ordinary code of projectured uses 3 such fields in 260 places. **Rejected:** each call
  writes the field, which adds lines to about 680 calls; a use keeps only the name, which another name then breaks.
- **Checked by:** [macro-program-edits.jl](../../probe/macro-program-edits.jl), a model with 112,559 random edits and
  merges and no wrong result, and [real-macros.jl](../../probe/real-macros.jl), with the 32 macros of projectured.

## 12. A merge uses each last common program

**Built in [Merge.gl](../../compiler/Merge.gl). A proposal.** Two programs can have more than one last common program, after merges in both
directions. A side did not change a part of a thing only when the part is equal in all of them. After a small merge, a definition can have other
last common programs than the rest ([decision 134](#134-a-small-merge-notes-an-origin-for-each-definition)).

- **Why:** with only one common program, a merge dropped a resolution without a message. A test shows this
  case.
- **Cost:** a merge can ask for a resolution that is not necessary.
- **No change of a side:** a use that got its thing by itself, because one thing has the name now. Nobody asked for it, so it gives no conflict. When the use got one
  thing on one side and another one on the other side, it is a conflict, because the merge can not know which one it means.
- **Both versions of a conflict have the names of the merged program.** An agent can change one of them and send it back.
- **Shown by:** [MergeTest.jl](../../test/MergeTest.jl), and 100,000 random steps in which a second description of the rules gave the same versions and the same
  conflicts.

## 13. Algorithms from Julia, where they are stable

**Built** for the print of the numbers, the tables of Unicode and the power of two floats; [decision 56](#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies) has the rule for the library. **The owner allowed copies; the choice is a proposal.** What is hard and does not change comes from
Julia, with its tests and its notice: rules of names and operators, the print of numbers, Unicode, sorting,
the C call rules of a processor. Inference, the selection of methods and the memory are our own.

- **Why:** the incremental design differs in these three parts, and nowhere else.

## 14. A test result depends only on the code

**Built. A proposal.** The time limit of a test counts processor time, and each test has a stack of one size that
the run process makes. The store keeps a result under the keys of the functions that ran, and it keeps only
`passed` and `failed`.

- **Why:** a kept result is used in other programs and at other times. So the load and the settings of the machine
  must not be in it.
- **The kind of the processor** is not in the key either, with one exception
  ([decision 141](#141-the-result-of-a-test-holds-on-each-kind-of-processor-but-not-when-c-gets-or-gives-a-float)).
- **Rejected:** a limit in clock time, which makes a test fail when other agents use the machine. The stack of the
  process, whose size is a setting. A kept `stack_full`: the function that could not start has no mark, so the
  record of the test would not name it. For the same reason, the store keeps no result of a test that caught a `StackOverflowError`
  and passed.
- **Shown by:** [TestRunTest.jl](../../test/TestRunTest.jl). A test reaches the same depth with each setting, and
  20 tests that share one processor pass. [ServerTest.jl](../../test/ServerTest.jl) makes random edits and merges.
  10,000 of them kept 222,970 results, and all were equal to those of an empty store.

## 15. A test runs in a copy of a process in C

**Built. A proposal.** A small program in C maps the code file, fills the table, and makes a copy of itself for each
test.

- **Why:** a test that crashes or never ends stops alone. Four tests take 0.5 ms with the start of the process.
- **Rejected:** a test in the process of the server, because a crash would end it. A Julia process for the tests,
  because its own memory hides what we measure.

## 16. After an edit, the server visits only the slots with another answer

**Built. A proposal.** The compiler lists each question that got another answer or another record. The server checks again only the slots of
these questions, and it copies all other checks and keys from the program before.

- **Why:** an edit with 10,000 functions reaches a few of them. A visit of all of them took 10 ms and 0.3 MB, also for a new name that
  changes no function.
- **The list counts from one program.** When the server compares with another one, such as for another branch, it visits each function.
- **Rejected:** a check of each function after each edit, which takes about 190 ms with the keys for 10,000 functions.
- **Cost:** the copies of the tables still grow with the program.
- **Shown by:** [BinderTest.jl](../../test/BinderTest.jl), [ProofTest.jl](../../test/ProofTest.jl) and
  [run-comparisons.jl](../../test/run-comparisons.jl): after 10,000 random edits, all checks and keys were equal to new ones.

## 17. The command lies in the folder of its store

**Built. A proposal.** The server puts `giulia` into the folder of the store, and the command finds the server
through its own place.

- **Why:** no setting can be wrong, and one machine can have more than one store.
- **Rejected:** a variable of the environment or a file of settings. An agent that forgets it would edit another
  store.

## 18. A small function is copied into its callers

**Built in [compiler/](../../compiler/). A proposal**, for the speed that the owner asked for. A function is small when its
tree has at most 20 nodes. The caller asks for the body of a small function, so the record of the caller holds it. All
other calls go through the table, also those in the copy.

- **Why:** without copies, the part of the compiler with the most small functions, its reader, needs 1.4 times the time of
  Julia. With them it needs 1.0 times. The whole compiler needs 0.7 times the time of Julia in both cases.
- **The limit of 20 nodes:** a limit of 40 makes the reader 7 % faster and the code 1.5 times as large.
- **Rejected:** copies in the copies. They gave no more speed. But in a program of 10,000 small functions, one edit
  compiled nearly all of them again, and the server used more than 3 GB of memory.
- **Rejected for now:** two kinds of code, a quick one after an edit and a fast one later. It keeps each edit
  local, but the proof must then cover both.
- **Two exceptions.** The first one, approved by the owner on 2026-12-25: a caller also copies the small functions that the code of an own `getproperty` or `setproperty!` for one name calls ([decision 55](#55-a-struct-can-say-what-its-fields-give)).
  Without it, each `document.title` has a call of the `getindex` of its cell.
  The second one, approved by the owner on 2026-12-30: the limit is 64 nodes for the read and the write of one item of an array ([decision 343](#343-a-loop-over-an-array-holds-a-copy-of-the-read-and-of-the-write-of-an-item)).
- **`@noinline` before a method** says that no caller holds a copy of it, as in Julia. It is a part of the content of the method, so an agent sees it, and a new one gives the
  callers new code. The owner approved it with the design of the weak references on 2026-12-22. A test needs it: it makes values in a function that ends, and
  a copy of this function in the test could keep their addresses in the frame of the test.
- **Cost:** a new body of a small function reaches the functions that call it. In the compiler itself, an edit of one
  function compiles 2.3 functions in the mean, 1 in the median, 3 at 90 %, and 71 at most.
- **Shown by:** [call-speed.jl](../../probe/call-speed.jl), and the measures in section 8.3 of the plan.

## 19. A slot is named by what the caller knows

**Built** by [decision 106](#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs).
**A proposal.** A call of `width` with an `Item` goes to the slot "`width`
for an `Item`". What is behind the slot is one method, or the code that selects one when the program runs.

- **Why:** a new method changes a slot, and no caller.
- **Rejected:** a caller that reads the list of the methods, as the first form of the probe did. One new method
  then reached each caller and each test.
- **Shown by:** [count-hard-features.jl](../../probe/count-hard-features.jl). [selection-costs.jl](../../probe/selection-costs.jl) for the speed: a selection needs 0.13 to 0.63 of the
  time of Julia. [select-methods.jl](../../probe/select-methods.jl) compares the selected methods with those of Julia.

## 20. A closure is named by its place

**Built** in part 2 of step 3 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **A proposal** of the assistant.
The type of a closure is the slot of its method and its number in the text there: `Closure {1, make_adder(Int)}`. An answer shows it as
`closure 1 of make_adder(Int)`. A value of this type holds the variables that the closure uses, in the order of their first use, and nothing else.

- **The check of the method checks each closure in place,** with the types that the variables have there. `ASK_CLOSURE` gives the slot of the code of one closure
  and its variables, so the code of a closure reads only its own part of the tree and this answer.
- **A pass of the check ends when no closure changed.** The checks of a method and of a closure run again until the variables and the closures that they knew at
  the start stay the same. Each checked closure keeps one text with its slot, its result type and its layout, which its check writes at its end, and two passes
  compare these texts. So a pass makes no text of a closure that it did not check. A number that grows with each change is not enough: a closure that changes
  and changes back in one pass would then cost one more pass.
- **A variable that can get another value after the closure was made** lies in a box, a value of the type `Shared {Int}` that can change. The function
  and its closures hold the box. The compiler finds these variables in the text alone, so the check of a body starts with them, and a function without
  such a variable has no box. The function makes the box of a variable at the start of the block that the variable belongs to: the function, a pass of
  a loop, or a block of a `try`.
- **The facts of a method** count the change of a box only for the closure that changes it. The method that made the box changed no object of its caller.
  A method that calls its closure has the facts of the code of the closure: what it changes, whether it ends, whether it gives the same result each time, and
  which exceptions can leave it. A method that only makes the closure has none of them. Only the run knows a function in a field or in an argument, so each
  fact about its call is unknown, and a declaration of the method counts.
- **Why:** a new body of a closure compiles one function, the code of this closure. The code of a function that takes closures is the same
  for all closures.
- **Rejected:** a type that holds the text of the closure. The function that takes it was then compiled again
  after each edit. **Rejected:** the check of a closure as a question of its own, which asks for the types of the variables. The method asks for the result
  type of the closure, so the two wait for each other.
- **Cost:** the number of a closure moves when a new closure comes before it. So an update of an instance compares the closures of the two programs, and is refused
  when a variable can hold a closure that moved ([instance.md](../package/runtime/instance.md#an-update)).
- **A closure in a request** of an instance has no method in the program. Its type holds the text of the request in the place of the slot, so a later request and a
  newer program can make its code again, and the store needs no new table. **Rejected:** the store or the instance keeps the texts of the requests, because each
  question about the closure then needs one more input.
- **Shown by:** [count-hard-features.jl](../../probe/count-hard-features.jl), and [ClosureTest.jl](../../test/ClosureTest.jl), which compares programs with closures with stock Julia.

## 21. The use of a field reads only this field

**Planned** for the language of the editor, in [its plan](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md).
**A proposal.** A function that uses a field reads its place and its type.
Data that can change, and a struct of more than two words, is behind a pointer.

- **Why:** a new field at the end reaches only the functions that make the value. In 400 commits of projectured,
  111 new fields were at the end and 24 at another place.
- **Rejected:** a read of the whole struct, which reached each function that used any field.
- **Shown by:** [count-hard-features.jl](../../probe/count-hard-features.jl) and
  [count-editor-edits.jl](../../probe/count-editor-edits.jl).

## 22. The compiler finds the type of an open call, and a promise is possible

**Built** for the type of the call, by [decision 106](#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs). The promise is **planned** in [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md).
**The owner**, who agreed to it. A call is open when the program selects its
method. Its type is the one that all methods give, or `Any` when they differ. An agent can write a promise: each
method of the function gives this type.

- **Why:** it needs no extra text in the code. With a promise, a method that breaks it gets the error, and no
  caller gets a new check. The tests that can reach the method wait for its repair, and then they have their kept results.
- **Rejected:** a promise that is necessary. Agents would write about 570 of them for the editor.
- **Cost:** without a promise, the first method that gives another type reaches all callers of open calls. At most
  about 5 % of the new methods of projectured had this effect.
- **Shown by:** [count-hard-features.jl](../../probe/count-hard-features.jl) and
  [count-editor-methods.jl](../../probe/count-editor-methods.jl), and with the real server by the test "an edit of a program with selections checks,
  compiles and runs only what it reaches" of [NewServerTest.jl](../../test/NewServerTest.jl).

## 23. The command `giulia run` is the process that runs the program

**Built. A proposal.** The server sends the changes of the program table to this process, and the process takes them
between two calls of `advance`.

- **Why:** an agent stops the program and reads its output as with each other command, and a crash ends only this
  command. From the start of an edit of one function to its new code in the program, 1.3 ms pass.
- **Rejected:** a process that the server starts. The agent then needs more commands, to read, to list and to stop
  the programs.
- **Cost:** the program stops when the server stops, because nobody then protects its code.
- **No requests:** a program that runs follows its branch alone, so `giulia run` gets no command that runs code in it. The instances of
  [the plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md) are for that: processes that wait for the requests of an agent.
- **Shown by:** [ProgramRunTest.jl](../../test/ProgramRunTest.jl).

## 24. A program refuses an edit that changes a struct in its state

**Built. A proposal.** The names, the fields and the types of each struct in the state must be the same. The program
continues with its old code, and it takes a later edit that brings the old struct back.

- **Why:** a step would read the values of the old state with the meaning of the new struct.
- **Rejected:** a check of the places in memory only. Two fields that change their places have the same memory, so
  the program would take a speed for a position.
- **Planned:** the update converts the values of an old struct ([decision 51](#51-an-update-looks-at-the-real-values)). The agent must start the program again today.
- **Shown by:** [ProgramRunTest.jl](../../test/ProgramRunTest.jl).

## 25. A step that breaks a limit does not end the program

**Built. A proposal.** A step that calls too deep or uses more than 1 s of processor time stops. The program prints
this and waits for an edit that changes its code. Then it does the same step again.

- **Why:** a function changes no data, so the state before the step is still correct. An agent repairs the function,
  and the program continues.
- **Rejected:** the end of the program, which loses the state.
- **Limit:** this stands on data that can not change. With data that can change, a step that stops can leave
  half of its work, so this decision must then be made again.
- **Shown by:** [ProgramRunTest.jl](../../test/ProgramRunTest.jl).

## 26. An answer is a text, and equal answers have one number

**Built in [compiler/](../../compiler/). A proposal.** A table gives each different text a number. A record holds the
numbers of the questions and of their answers.

- **Why:** two answers are equal exactly when their numbers are equal. A record is a list of numbers, and a comparison
  costs the same for each answer.
- **Rejected:** a hash for each answer, which is larger, and which is equal for two answers by a small chance.
- **Cost:** an answer must be written as a text and read again.

## 27. A question that waits stops, and a loop continues

**Built in [compiler/](../../compiler/). A proposal.** The type of a function can depend on the next function, and so
on. When such an answer is missing, the computation stops. A loop computes the missing answer, and then starts the
computation again.

- **Why:** a chain of 10,000 calls needs no deep stack. The loop also sees a circle: the missing question waits already.
- **Rejected:** a question that calls the next one. A long chain then needs as many calls in the compiler.
- **Cost:** a function starts again for each callee that has no answer yet. After an edit, most answers are there.
- **Shown by:** [CheckerTest.jl](../../test/CheckerTest.jl) with a chain of 10,000 functions, and [CheckerTest.gl](../../test/CheckerTest.gl) with circles.

## 28. A record holds the compiler functions that made the answer, and no others

**Built in [compiler/](../../compiler/). A proposal.** Each function of the compiler leaves a mark when it runs. The
functions that find another answer on the way do not belong to the record of the first one.

- **Why:** the record is then the same each time. An edit of one function of the compiler computes only the answers that
  used it.
- **Rejected:** all functions that ran. The record then depended on which answers were there before.
- **Shown by:** [ProofTest.jl](../../test/ProofTest.jl), which compares the records too.

## 29. The text for LLVM is the key of the machine code

**Built in [compiler/](../../compiler/). A proposal, and it replaces decision 4.**
The text has no names of the program and no numbers of slots. The key is the hash of the text, of the slots that it
calls, of the version of LLVM, and of the kind of processor.

- **Why:** LLVM gets nothing else, so the key can not forget a fact. A new name of an argument or of a field makes no new
  machine code.
- **Rejected:** the key of decision 4, which holds names, and the version of the whole compiler.
- **Cost:** the system must write the text before it knows that the code is there.

## 30. Names have only ASCII letters, and the reader is our own

**Built in [compiler/](../../compiler/). A proposal.** The reader is written in the language. It accepts a part of
Julia, and it rejects a text when Julia rejects it. It is stricter than the parser of Julia in a few points, such as a
name with other letters, or `in` as a name.

- **Why:** the compiler can not use the parser of Julia when no Julia process runs. A rule for the letters of all
  languages needs large tables, and the sources of projectured use other letters nearly only for operators.
- **Rejected:** a copy of the parser of Julia. It uses many features that the language does not have.
- **Two operators are no letters of ASCII:** `÷` ([decision 185](#185-the-signs-of-div-and-rem-are-other-names-of-these-functions)) and `∘` ([decision 189](#189-two-signs-are-operators-without-a-meaning-in-the-language)).
- **Shown by:** [ReaderComparisonTest.jl](../../test/ReaderComparisonTest.jl).

## 31. Each request has a task of its own, and one lock guards the store

**Built. A proposal.** One server process answers all agents. A request holds the lock only while it reads or writes
the store. It does not hold it while it checks a program, makes machine code or runs tests. These three use all
processors. Two requests that need the same code at the same time make it once.

- **Why:** the agents share the checks and the code in memory, and the work of one agent does not hold another one.
- **Rejected:** a server process for each agent. Each one needs about 280 MB, and it learns again what another one
  knows. A lock for each branch, because the database has one writer, and the work under the lock is short.
- **Limit:** two requests that test the same new program at the same time both run its tests.
- **Shown by:** [ManyAgentsTest.jl](../../test/ManyAgentsTest.jl), and the measures in section 9.7 of
  [the first plan](../../plan/done/the-smallest-language-runs-the-whole-cycle.md).

## 32. Machine code goes only when no process can call it

**Built. A proposal.** The server writes down which code each test run and each program that runs can call. A program
answers each change of its table. Only after this answer, the server gives the old code free. A new server waits until
the programs of the old one ended. New code goes into the places that are free.

- **Why:** a program that calls code which is not there any more does something wrong without a message.
- **Rejected:** to wait for some time, because a step can take longer, and a process can be stopped. To keep all code
  while a program runs, because a program can run for days. To move the code together, because each program that runs
  has the addresses in its table.
- **Shown by:** [CollectTest.jl](../../test/CollectTest.jl), which stops a program in the middle of a step, deletes
  the old code and writes new code into its place.

## 33. The store keeps no history

**Built. A proposal** for what `collect` keeps. That versions which nobody uses are deleted is a decision of the
owner. `giulia collect` keeps the newest program of each branch, and the programs from which a merge of two branches
can start. It joins the programs between them. An agent that needs an old version makes a branch for it.

- **Why:** this is the least that gives the same answer to each command as before.
- **Rejected:** to keep the last programs, or those of the last days. Such a number is a guess, and a branch says
  exactly what somebody still needs.
- **Cost:** an agent that brings back an old text compiles and tests it again.
- **Shown by:** [CollectTest.jl](../../test/CollectTest.jl), which compares with a store that keeps all.

## 34. One region of memory for each run

**Built in [compiler/](../../compiler/) and [Machine.c](../../runtime/Machine.c). A proposal.** Texts, arrays and structs
that can change lie in one region. At the end of the run the whole region is free. A run can use 4 GB, and this number is the same
on each machine. Only the processes of the server have more ([decision 267](#267-a-process-of-the-server-has-8-gb-of-memory)). A run of `call_function` divides its region into pages, and a search frees them during the run
([decision 91](#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value)). In a traced run and in the
compiler in the process of Julia, the values lie one after the other, and nothing becomes free before the end of the run.

- **Why:** the compiler and a test end soon, so they need no garbage collector. A process that takes over the next run
  uses the same pages again.
- **Why a limit:** a run that takes more and more memory must end, and it must end in the same way on each machine.
- **The garbage collector** that the editor needs: decisions [91](#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value)
  and [92](#92-a-search-moves-the-values-of-each-nearly-empty-page).
- **Cost:** the state of a program that runs can hold only numbers, `Bool` values and structs of them. One compile of the
  compiler's own source, 222 kB, uses 129 MiB.
- **Shown by:** [LanguageTest.jl](../../test/LanguageTest.jl).

## 35. A C function has a slot with code of its own

**Built in [compiler/](../../compiler/). A proposal.** The slot has the name that the source gives, such as
`ccall((:strlen, LIBC))`. Its code is a small block, which gives the address of the function. The first call asks the
process to open the library, and the process keeps the address.

- **Why:** a C function then has a key, a mark and a version, as each other function. So the keys, the records, the
  results of the tests and the programs that run needed no new rule.
- **The same end as in Julia:** a library or a function that is missing ends the run only when the program calls it.
- **Rejected:** the address of the function in the program table. The server must then send the names of the libraries
  with each program, and the compiler could not say what a version of a library changes.
- **Cost:** each call first gets the address from the process. A program that runs keeps each library that it opened, so it
  takes another library after an edit, but not a new file with the same name.
- **Shown by:** [LanguageServerTest.jl](../../test/LanguageServerTest.jl).

## 36. A program that ends its run says why

**Built. A proposal.** `error`, an index outside of an array, a division by zero, a number that does not fit, `pop!` of an
empty array, a broken condition, too much memory, and a missing C function end the run. The outcome is `stopped`, with a reason, such as
`the index 4 is outside, the number of elements is 3`. The store does not keep this outcome. The reason of a broken condition has the names of now
([decision 104](#104-a-broken-condition-is-data-until-something-shows-it)).

- **Why:** the reason is what an agent needs first. The same programs stop in stock Julia with an exception.
- **Rejected:** a crash by a signal, as in the prototype. It can not be told from a fault of the compiler.
- **More:** the report of a fault (decision 8) gives the calls that waited when the run ended.
- **An exception:** each of these reasons is an exception that a `catch` can take, but for full memory
  ([decision 50](#50-a-fault-is-an-exception)). A broken declaration is none. The answer names its type in the field `exception`.
- **Shown by:** [LanguageTest.gl](../../test/LanguageTest.gl), which has what stock Julia gives for each such case, and [LanguageTest.jl](../../test/LanguageTest.jl), which has the ends of runs.

## 37. The code of a request runs in the instance, and a copy is the backup

**Built in the server in the language**, by steps 4 and 5 of [the-tools-of-an-agent-are-functions.md](../../plan/done/the-tools-of-an-agent-are-functions.md)
([instance.md](../package/runtime/instance.md)). **The rule:
the owner. The way: a proposal, after an idea of the owner.** An instance is a process in which an agent runs code, as in a
REPL. A request takes effect completely, or not at all. The process makes a copy of itself before each request. The copy
takes its place only when the code fails.

- **Why:** the code runs once, and the instance stays the same process, with its open libraries.
- **Rejected:** a trial in the copy and then a second run in the instance, the first idea of the owner. The code runs two times,
  and the second run can end in another way. Also a copy that becomes the instance after each good request, because the
  instance is then a new process each time.
- **Cost:** 41 to 80 ms for each request of an instance with 1,000 MB, and 0.4 to 0.9 ms with 10 MB.
- **Limit:** a file that the code wrote stays.
- **Without a backup:** the owner decided on 2026-12-18 that the backup is there by default, and that `giulia start --no-backup` makes an instance
  without it. It is for many short requests in a large instance, and for a C library with threads of its own, which a copy can stop. When the code of
  such an instance fails, the variables can be changed in part, and the answer says so. The branch still takes an edit only when the code ends well.
- **The reason of a crash says only what the backup can know** ([instance.md](../package/runtime/instance.md#the-reason-of-a-crash)). The backup is a child of the instance that died, so it gets no number of a signal. It compares
  the kills for a full memory in its control group before and after the request. **Rejected:** a guess from the size of the instance, because the answer could then name a wrong cause.
- **Planned: a program with a window** has a backup only when the request asks for it with `--copy`. The owner decided on 2026-12-22 that this is an exception
  to the rule: when a request without `--copy` fails, its changes stay, and the answer says so
  ([section 3.7 of the plan](../../plan/pending/a-live-program-takes-a-changed-struct.md#37-a-program-that-a-person-starts)). **Rejected:** a backup
  before each request. A copy of the process needs a closed window, so the window of the person then goes away for a moment at each request of an agent.
- **Shown by:** [instance-kill.c](../../probe/instance-kill.c), where a process dies at each point of a request, and
  [instance-copy.c](../../probe/instance-copy.c) for the cost.

## 38. Two runs go side by side, and only the calls of changed functions are compared

**Built in [TracedRun.c](../../runtime/TracedRun.c) and [Comparison.c](../../runtime/Comparison.c). A proposal.** The program
where the test fails and the last one where it passed run in one process. Each run stops at the start and at the end of each call of a
changed function. The process then compares the result of the call and the places that it wrote.

- **Why only these calls:** the language has no global state. So a function that did not change gives the same for the same arguments and
  the same memory.
- **Why the places that a call wrote:** a function such as `peek` reads one word, but it can reach the whole program. In one compile of
  the compiler, a comparison of all memory that a call can reach reads 770 MB for the median function and 2,100 GB for the largest one.
  The places that the calls wrote are 16,000 and 22 million.
- **Rejected:** a search for the first moment where the memory of both runs differs, with copies of the process. It reads less, but it
  misses a value that only a local variable of a waiting function holds.
- **Rejected:** to write down all calls of both runs and compare the two lists. One compile has 13.3 million calls.
- **A difference without an effect is no difference.** When two changed functions do not do the same inside of a common call, both runs
  go on to the end of this call. If it gives the same, the search goes on.
- **Cost:** the code for such a run is made at the first report that needs it. For a test that gave `false`, it is made only for the functions
  that can reach a changed function and for those that a changed function can reach. With 10,000 functions in the test, this made a report
  9 times faster, and the first report 47 times.
- **Limit:** when a changed function gives something else and an unchanged function uses it, the report names this call, also when the
  difference does not matter for the test.
- **Shown by:** [compare-runs.jl](../../probe/compare-runs.jl) for the cost, and
  the random comparison `reports` of [run-comparisons.jl](../../test/run-comparisons.jl) with random faults in the compiler.

## 39. A comment stands beside the tree

**Built in [Note.gl](../../compiler/Note.gl). A proposal.** A tree holds only what the compiler needs. A list beside it holds the
comments and the spelling of some numbers and texts, such as `1_000`, `"\x41"` and `"""…"""`. Each entry has the number of a node.

- **Why:** the tree, the numbers of its nodes and the keys of the machine code are the same with and without comments. So a new comment
  compiles nothing, and no part of the compiler has to go over a comment.
- **A comment has one of three places:** above a definition, a field or a statement; behind it in the same line; or in the last lines of a
  block. A comment in an expression goes above its statement, and one behind an `end` into the last line of the block.
- **Rejected:** a node of its own for each comment. The numbers of the nodes then change with a comment, and an error names its place
  with such a number.
- **Rejected:** a place for a comment before an `else`. Of the 26,253 comments in lines of their own in the Julia sources of the projectured editor,
  3 stand there. They become the last lines of the block before it.
- **A text in `"""…"""` is in the list without the spaces that its lines share.** The printer gives the lines the spaces of the new place. So the tree holds only the bytes of the
  text, and `"a\nb"` and its long form have one key. A text in a place that must stay in one line, such as the head of an `if`, loses the long form.
- **Limit:** empty lines in a function are lost. In the same sources, 569 of 8,160 functions have one.
- **Shown by:** [PrinterTest.gl](../../test/PrinterTest.gl), the kind `printer` of [comparison/](../../comparison/compare.jl), and [SmallFormTest.jl](../../test/SmallFormTest.jl) with 1,500 random texts.

## 40. The tree alone decides how the code looks

**Built in [Printer.gl](../../compiler/Printer.gl). A proposal in the plan of [the bound database](../../plan/done/the-program-is-a-bound-database.md),
which the owner approved.** The printer makes each line end and each space. The same definition always has the same text.

- **A line has at most 100 characters.** A statement that is longer goes on below the place where its list or its operation starts. When
  this place is right of column 51, the next line starts 8 spaces after the statement. A first value without a place for a new line, such as `a.b` or
  `Int[]`, stays in the line of its bracket, so the value before the bracket is broken when both do not fit. The names in `a, b = value` stay together, so a value whose
  first line is too long there starts a new line behind the `=`. In the same way, the value of a closure starts a new line behind the `->` when the places in the value are not enough.
- **Longer lines stay** for a comment, whose lines belong to its writer, and for a name or a text that is too long. A long text with line ends
  in it keeps them as line ends.
- **A comment behind code starts in column 46.** It does not depend on the lines around it, so a change of one line changes no other one.
- **Parentheses** stand where the order of the operators needs them, and always around an operation with bits beside another operator,
  because few people know this order.
- **Rejected:** one element of a list in each line. The database does the merge, so a merge by lines does not decide the form.
- **Result:** of the 6,546 lines of the compiler, 353 change, and nearly all of them were longer than 100 characters.
- **Shown by:** [PrinterTest.gl](../../test/PrinterTest.gl): the reader makes the same tree of the printed text; and the kind `printer` of [comparison/](../../comparison/compare.jl): Julia reads the same program.

## 41. One machine code for each method, and more only where the program asks

**Planned** in
[the plan of the calls that select their method](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md).
**The owner.** A method has one machine code for its declared types. An agent asks for
one code for each type with a type parameter: `f(a::A) where {A<:Item}` in place of `f(a::Item)`. Both define the same method.

- **Why:** a method needs less work and less memory. Julia has 65,840 codes for 15,214 methods of projectured. And the choice is in the
  program, so it never changes alone.
- **Rejected:** one code for each list of exact types, as in Julia. An edit of one method then compiles many codes.
- **Rejected:** a rule of the compiler that selects the methods. The 50 methods that matter most in projectured have no common sign.
- **Cost:** with one code for each method, a key press in projectured needs 4.5 times the time of Julia. With exact codes for 50 of its
  methods it needs 1.3 times, and the print of another document 1.4 times. So an agent must find these methods, and the planned command `codes` measures
  them.
- **Shown by:** [one-code-costs.jl](../../probe/one-code-costs.jl), with the editor in Julia.

## 42. A type that the compiler did not know runs general code

**Built** by [decision 188](#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows). **The owner.** A method with a type parameter has an exact code for each type that the text
of the program or its tests use, and one general code for all others. The general code reads the types while it runs.

- **Why:** a program never waits for the compiler, and it needs no compiler when a user gets it. Which codes can exist depends only on the
  program and its tests. Which of them the store has already also depends on what ran, and no result depends on it.
- **The run of a test can wait** at the first call of a function, and only there ([decision 309](#309-a-test-can-wait-for-the-machine-code-of-a-function-and-set-names-only-a-missing-function-that-a-test-calls)).
- **Rejected:** the program waits until the code exists, as in Julia. The first key press is then late.
- **Rejected:** an error for a type that the compiler did not know. A correct Julia program then fails.
- **Cost:** two kinds of code must give the same result, so the proof must cover both.
- **Shown by:** [general-code-costs.jl](../../probe/general-code-costs.jl). After 8 other documents, a document of projectured uses a new list of types
  in 0.05 % of its calls, in the median. [selection-costs.jl](../../probe/selection-costs.jl): general code needs about 0.2 of the time of the general code of Julia.

## 43. A content is a text with numbers in the place of names

**Built in [Binder.gl](../../compiler/Binder.gl). A proposal.** The store holds the text of a definition, as the printer writes it, and each name in it that
means a thing is the long number of this thing. The compiler gets this text.

- **Why:** the compiler sees no name, so a new name compiles nothing and makes no test run. Each definition has one text, so equal contents have one
  hash. A person can read the store, and stock Julia can run a content.
- **Rejected:** a tree in the store, as the plan said first. It needs a form of its own on the disk, and it holds the same.
- **Rejected:** a text with names, and a table with their numbers beside it. A new name then changes the text, and the compiler must
  know that this is no change.
- **The long numbers are random,** with 10 characters, so two stores do not give one to two things. But the long number of a group comes from its
  name. So two branches that make a group with one name make the same group.
- **An answer about a program has long numbers too,** also in its errors, and the server writes the names when an agent reads it. Three facts still come from a
  name: if the program has the thing, if the name is that of a test, and if it is that of a type for which Julia has more constructors, such as `Set`.
  `ASK_NAME_ROLE` gives only these. So a new name makes the compiler check no function again, unless one of these facts changes.
- **In part:** a declaration that a function of C depends only on its arguments is a name (decision 9). A new name of the library ends it, the tests that call the
  function then run again, and their results can be old.
- **Cost:** a content is longer than the text with names, and each text that an agent sees must be made. One definition needs 0.04 ms.
- **Shown by:** [BinderTest.jl](../../test/BinderTest.jl), which counts what each new name makes the compiler do, also in a program with wrong uses.

## 44. A name has its number only where the name is not enough

**Built in [ShownText.gl](../../compiler/ShownText.gl). The owner agreed to the rule** that a name without a number means the only thing that has
this name. The answers of the server follow from it, as a proposal: they write `wrap` when one thing has this name, and
`wrap₄₁₂` when more than one has it. **The small number is a decision of the owner.**

- **Why:** an agent can send each text back that it read, and each use means the same thing as before. In a normal program, no name has a number.
- **Rejected:** the long number in the name, as in `var"wrap~k3f9a2m7qd"`. It is hard to read, and nothing in it helps an agent.
- **Two numbers for each thing:** the long one is random, so two stores never give it to two things, and the contents have it. The small one counts the things
  of a store. It is a part of the thing with versions of its own, so a new small number compiles nothing.
- **A field takes its number from the same counter,** and not from its struct. A use shows the number of a field when the object has another type
  by now, and then a number inside a struct does not say which struct it means.
- **The digits stand below the line,** because `wrap412` is an ordinary name. So no name of an agent can look like a name with a number. In Julia, `x₁` is an
  ordinary name; in Giulia it is the thing 1 with the name `x`.
- **Rejected:** a number in each name, because an agent reads and writes it in each edit.
- **Rejected:** the thing that the old version of a definition used under this name. The probe of step 1 of the plan found texts in which a name then
  changed its meaning without a message.
- **Shown by:** [BinderTest.jl](../../test/BinderTest.jl), which sends the text of each definition back after random edits.

## 45. Each edit names the program that it was made from

**Built. The owner agreed to this for `set`, and the other commands are a proposal.** `set`, `rename`, `move`, `delete` and `bind` have
`--from <program>`. The server makes the edit in this program. When the branch has a newer one, it merges the edit into the newer one.

- **Why:** a name in a request means what it meant when the agent read it. Without the number, `giulia delete main wrap` can delete another
  `wrap` than the one that the agent saw.
- **Rejected:** a number only when a name is not clear. The server can not know what the agent read.
- **A request takes effect completely, or not at all.** This is a rule of the **owner**. So the merge of a request refuses some edits that a merge of two branches
  takes, for example when both moved a thing. [program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program) has the table.
- **The program must be in the history of the branch.** Otherwise the edit is refused, also when `giulia collect` deleted the program.
- **The answer gives the number that fits to the texts of the agent.** The owner agreed to this. After a merged edit, the store also has the program of `--from` with this
  edit alone, and the merged program was made from it and from the one of the branch. `program` in the answer is this program, and `merged` names the one of the branch.
  - **Why:** the number of the merged program says that the agent read the edits of the others. Her next edit then takes them away without a conflict, or deletes their
    new definitions with `--whole`.
  - **Rejected:** a field that only names the program of the other agent. The agent must then read each definition again, and she loses the edit when she does not.
  - **Rejected:** the server refuses the edit until the agent read the change. This needs a name for each agent, and the server still can not know which text she has in mind.
  - **What the agent must know:** a text keeps the number of the answer that gave it. The number of `list`, `uses`, `test`, `merge` or `evaluate` does not fit to an older text.
- **Shown by:** [MergeTest.jl](../../test/MergeTest.jl), with random edits from older programs: no use meant another thing than in the program of its text.
  [MergedEditTest.jl](../../test/MergedEditTest.jl) and the comparison `agent-texts`: no edit takes the edit of another agent away without a conflict.

## 46. A place is a group and a key between two others

**Built in [Place.gl](../../compiler/Place.gl). A proposal.** The key of a thing is a text, and the order of the keys is the order of the things in
the group. A new key between two others is longer than they are when there is no shorter one. It also has some random digits.

- **Why:** a thing that moves gets one new version, and nothing else changes. Two agents that put a thing into one group change no common part,
  so their merge has no conflict.
- **Rejected:** a list of the things in each group. Each new thing changes it, so two agents always meet there.
- **Rejected:** a number for each place. Between 3 and 4 there is no other one, so things that do not move get new numbers.
- **Shown by:** [BinderTest.jl](../../test/BinderTest.jl), with 8,000 random keys and 200 moves.

## 47. A search gives memory back, and moves values out of nearly empty pages

**Built for a run with one thread**, by step 2 of [the program gets its memory back](../../plan/pending/the-program-gets-its-memory-back.md):
decisions [91](#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value),
[92](#92-a-search-moves-the-values-of-each-nearly-empty-page) and [95](#95-gcgc-starts-a-search-and-a-search-gives-free-pages-back-to-the-system) to
[98](#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask) say how. The stop of the tasks
comes with the tasks. **The owner.** All tasks stop while the
system finds the data that the program can still reach. Then it moves the live values out of pages that are nearly empty, and these pages become free. The marks
are beside the data. A search starts only after the program used a set amount of memory, such as 256 MB, and never because of time.

- **Why moves:** a page is free only when no value in it is alive. With 80 million small values of which 1 % stay alive, the heap of Julia has 41 MB when they lie
  together and 696 MB when each one lies alone. A C program with the moves has 37 MB in the second case.
- **Why beside the data:** a process that shares pages with another one does not write into them. Most tests end before the first search.
- **What does not move:** a value that a running function can point to, a value that the program declared as fixed because C keeps its address, and a
  page that the process shares with its parent. `objectid` is a stored number, so a move does not change it.
- **Rejected:** to count the users of a value, because values in a circle never become free. Also a search beside the program that runs, because each write then costs
  time. **Rejected:** to move nothing, as Julia does, and to move all values each time.
- **The time:** a search of the live values of one document of the projectured editor takes about 4 ms, and one of 51 documents takes 59 to 87 ms.
- **Shown by:** [editor-memory.jl](../../probe/editor-memory.jl) for the need: the projectured editor makes 4.7 MB with each key. [search-memory.c](../../probe/search-memory.c)
  for the time and the memory, with the values that [write-live-values.jl](../../probe/write-live-values.jl) wrote.

## 48. Scoped values, and no other global state

**Built** by [decision 159](#159-a-scoped-value-has-its-first-value-in-a-method-and-the-run-takes-back-what-a-with-set). **The owner.** A function reads its arguments and the scoped values that its callers set. The program declares each scoped value
with its type and its first value. Only `with` sets it, for the call inside. A new task gets the values of the task that started it.

- **Why:** a cell of projectured must know which cell computes now. Between the two are functions that know nothing about it.
- **Why the record stays complete:** a test starts with the first values, and only code of the same run can set them.
- **Rejected:** one more argument for each function between the two. **Rejected:** a global variable, because a test then depends on what ran before it.

## 49. A weak reference does not keep its value

**Built** by part 1 of step 4 of [the-program-gets-its-memory-back.md](../../plan/pending/the-program-gets-its-memory-back.md). `WeakKeyDict` is planned there. **The owner.** `WeakRef` has the
meaning of Julia. There are no finalizers: a program closes its files itself.

- **Why:** a cell knows its readers, and it must not keep them alive. With ordinary references, one walk of the caret in projectured left 690 MB that never became free.
- **Why no finalizers:** they run at a moment that the program does not know. Projectured uses none.
- **A result of a test in which a search made a `WeakRef` empty can be old.** Two machine codes of one method can use different amounts of memory, so
  the search starts at another place. The owner approved this with the design on 2026-12-22.
- **The search finds the weak references by a sign on their pages, a proposal.** The marks of a page say where its values start, so no list is necessary, and a program without a
  `WeakRef` pays one test for each page. **Rejected:** a list of all weak references. It needs memory in each search, and a program can have a million of them.
- **The number of the content of an argument skips the value of a `WeakRef`, a proposal.** A search between the two numbers of a method that declares `!writes` can make the reference
  empty, and the run would then end with a wrong fault. So a method that writes the field `value` of a kept argument is found by the compiler, and not by the run.
- **Shown by:** the tests of the weak references in [LanguageTest.jl](../../test/LanguageTest.jl), which compare with stock Julia, also when each page moves at each search, and the tests of the kept results in
  [ServerTest.jl](../../test/ServerTest.jl) and [NewServerTest.jl](../../test/NewServerTest.jl).

## 50. A fault is an exception

**Built** by parts 1 to 4 of step 3 of [the-program-gets-its-memory-back.md](../../plan/pending/the-program-gets-its-memory-back.md): `try`, `catch`,
`finally`, `throw`, `rethrow()`, `error` as a throw, the exceptions of the faults, a full stack as an exception, and the list of the calls. **The owner.** `try`, `catch`, `finally` and `throw` work as in Julia. Each fault with a reason becomes an exception with this reason, also a
full stack. Full memory ends the process. A throw has the list of the calls that waited: each with its function and the text of its expression.

- **Why:** an editor must go on when one part of it has a fault.
- **Why no lines:** decision 8. An expression says the place, and a comment above it changes nothing.
- **The way is a proposal:** `try` saves the place and the stack pointer in its frame, and `throw` goes back to them, as
  `llvm.eh.sjlj.setjmp` and `llvm.eh.sjlj.longjmp` do ([machine-code.md](../package/compiler/machine-code.md#exceptions)).
- **The list of the calls finds the frames in a table behind each block, a proposal:** LLVM writes how far the stack pointer is from the end of the frame at each place, and
  the server keeps it with the number of each call ([machine-code.md](../package/compiler/machine-code.md#the-table-of-the-calls)). The answers of `test`, `explain` and `evaluate`
  have the list in the field `calls` ([runtime.md](../package/runtime/runtime.md#the-calls-that-waited)).
- **A form that Giulia does not have yet ends a test and is an exception in an executable** ([decision 317](#317-a-missing-form-is-an-exception-in-an-executable)).
- **The value of `catch_backtrace()` is closed: the owner, 2026-12-22.** A program can keep it, pass it on and print it, and the call stands only in the text of a `catch`. It holds the function
  and the call of each entry, and no address, so each run gives the same value. The text comes later, with `showerror` in the library.
- **A list has a fixed size, a proposal:** the first 15 calls and the last 5, because no answer shows more. So a `finally` and a `catch` keep it in the frame of their function, and a `try`
  costs nothing for it. **Rejected:** complete lists that lie on each other in the memory of the machine. Each way out of a `try` must then clean them up, and a full stack makes a list of
  100,000 calls.
- **Rejected, a proposal:** a frame pointer in each function, so that the list can follow the frames. It costs programs without a `try` up to 14 %
  more instructions: Fibonacci 501,497 and 573,139 for one round, BinaryTree 8.07 and 9.04 million.
- **The types of the exceptions: the owner, 2026-12-20.** The compiler knows `Exception` and the exception types of Julia with their fields, as it knows
  `Symbol`, so each program has them and no program can define them.
- **The fields that are not in the language yet: the owner, 2026-12-22.** A fault throws its exception now, and the compiler refuses to read a field that
  needs a tuple or a function as a value ([language.md](../package/compiler/language.md#the-exceptions-of-the-faults)).
- **A broken condition: the owner, 2026-12-22.** A broken `requires` or `provides` throws a `ConditionError` with the fields `kind`, which says whether the
  caller or the method is wrong, and `value`, what the method gave. A broken declaration still ends the run. **Rejected:** an `ErrorException` with
  the text of the condition. The run process has no names, and a kept result of a test that reads such a text goes stale with each rename.
- **The place of the condition is a hidden field, a proposal:** the exception holds the slot of the method and the place of the condition
  ([decision 104](#104-a-broken-condition-is-data-until-something-shows-it)), so a `rethrow()` ends the run with the reason of the first throw. No program can read this field.
- **The `catch` makes the exception, a proposal:** a check gives the kind of its fault and two numbers to the machine, and the code of the `catch` asks the machine
  for the value. So a check costs what it costs without exceptions, and only a function with a `try` needs the types. **Rejected:** each check
  makes the value, which puts the types into the code of each function with an index.
- **A full stack is a proposal in its form:** a function of the machine starts only when the stack has 128 KB or more for it, and else the exception comes before its
  start ([runtime.md](../package/runtime/runtime.md#a-full-stack)). A C library that needs more ends the run. **Rejected:** a jump out of each C function,
  which can leave a table of the machine half changed or a lock of the library taken. **Rejected:** a page that opens for the functions of the
  machine and closes after them. The last `catch` left it open, and the next recursion then ended inside a C function.
- **The reason without a `catch` is a proposal:** the type of the exception and its fields give it: the text of an `ErrorException`, as for `error(text)`,
  the reason of the fault for an exception of a fault, and the print of another value. So `rethrow()` and `throw(exception)` give the reason of the first
  throw. The answer of a run that stopped names the type in the field `exception`. `giulia run` and an executable write only the reason.
- **The declarations of a method are a proposal:** a `catch` and a `finally` make the declarations active that were active at the start of
  their `try` (decisions 122 and 123). A method that a throw leaves gets no check of what it declares to change, as it gets none of its
  `provides`, because it gives no result. So a method that changes a kept argument and then throws breaks its `!writes`, and the run does
  not see it.
- **The facts of a method with a `catch` are a proposal:** a throw changes nothing. The steps of a method do not follow a thrown value. The
  exception that a `catch` gets is a new object or an object of an argument, and it can hold each one of them, because a call can throw only what it
  reaches. For the rule of a declaration, it is a new value, as the result of a call about which nothing is known (decision 123).
- **Rejected:** each function tells its caller if it failed, which costs each call one more test. **Rejected:** tables as in C++, with which a throw is slow.
- **Shown by:** [exception-and-dictionary-costs.jl](../../probe/exception-and-dictionary-costs.jl) for Julia: 5 ns for a `try`, and 3.5 µs for a throw that is 10 calls deep. [exception-costs.c](../../probe/exception-costs.c)
  for the form of the plan: 1.2 ns and 0.03 µs. [exception-measures.jl](../../probe/exception-measures.jl) for Giulia: 2.3 ns for a `try`,
  and 51 to 109 ns for a throw that is 10 calls deep, with the list of the calls.

## 51. An update looks at the real values

**Built** in step 5 of the same plan ([OldValue.h](../../runtime/OldValue.h), [InstanceUpdate.gl](../../server/InstanceUpdate.gl), [instance.md](../package/runtime/instance.md#an-update)).
**The owner.** An update of a running program looks at the values that the program can reach. The search of decision 47 counts
the values of old structs, and the answer names the places of the first few. **Planned: the owner, 2026-12-22:** the update converts them. The system copies each field that
stayed, and the agent writes an expression for the rest ([its plan](../../plan/pending/a-live-program-takes-a-changed-struct.md)). Until this plan is built, such an update is refused.

- **The server knows the programs, and the instance knows the values.** The server compares each type of the instance in both programs and sends its kind. The check and the change are one request, so
  nothing runs between them.
- **The hot loop of the search does not change.** The check reads the marks after the search, so a program without an update pays nothing.
- **Why:** a field can hold a value of any type. A check of the types alone would then refuse each update of a struct.
- **Rejected:** a conversion by the system alone. No general rule says what the new data must be. So the agent asks for each update, and an update that needs an
  expression gives a list first and changes nothing.
- **Cost:** one full search for each update that changes a struct that the instance has.
- **Shown by:** [OldValueTest.jl](../../test/OldValueTest.jl), with each place where a value can be and with random graphs, whose ways the test runs as code, and
  [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl).

## 52. A dictionary gives its entries in the order of the program

**Built** by [decision 218](#218-a-set-holds-its-keys-and-an-index-without-a-type-parameter-holds-their-hashes) and [decision 224](#224-a-dictionary-holds-two-lists-and-the-index-of-the-sets-and-a-loop-ends-at-a-new-key). **The owner.** `Dict`, `IdDict` and `Set` give their entries in the order in which the program put them in. A new value for a key keeps the place of
the key. `==` ignores the order.

**Two rules of the owner, 2026-12-22.** A loop can remove entries from its dictionary, and after a new key its next step throws an exception. A struct with its own `==` and without its own
`hash` can not be a key. In both cases Julia goes on, and the result can be wrong. The design is in
[section 18 of the plan](../../plan/pending/the-program-gets-its-memory-back.md#18-the-design-of-step-4).

- **Why:** the order of Julia comes from the hash. For keys that are objects, it differs from process to process, so the result of a test can differ too.
- **Rejected:** the order of Julia for texts and numbers. Giulia must then copy the hash and the growth of its tables exactly.
- **Cost:** the same look-up in small tables. The Julia package with this order needs two times as long in a table with 10,000 texts. For a delete in a
  table with 100 texts, it needs six times as long. The plan has limits for its own form.
- **Shown by:** [exception-and-dictionary-costs.jl](../../probe/exception-and-dictionary-costs.jl) for Julia, and [dictionary-in-order.c](../../probe/dictionary-in-order.c) for the form of the
  plan. With 10,000 texts, it needs 0.8 of the time of `Dict` to look one up, and the same memory.

## 53. An open use of a field keeps its name

**Built in [OpenField.gl](../../compiler/OpenField.gl) and [Machine.c](../../runtime/Machine.c)** by step 2 of
[a field is found by its name](../../plan/pending/a-field-is-found-by-its-name.md); the answer to a new name is step 5. **The owner.** `item.size` is an open use when the compiler does not know the
struct of `item`. It finds its field when it runs, and puts the result into the table of selections of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). The answer to a new name of a field lists each open use that can
mean it.

- **Why:** one number can not mean the fields of two structs. In projectured, 44 % of the uses are open.
- **What keeps a test right:** the table is a part of its record. The record has the name `found size(Item)`, and its key is what the compiler finds for `size` in `Item`: the type, the
  number and the place of the field. So a test runs again after a new name of the field, and also after a new order of two fields of one type, which changes no code. A new struct with a
  field `size` repeats no test.
- **Rejected:** each use must know its struct, which needs a change in about 15,000 places. **Rejected:** all fields with one name are one thing. A new name then changes structs that
  nobody meant.
- **How the run gets the names:** [decision 158](#158-a-run-gets-the-names-of-the-fields-beside-its-table).
- **Shown by:** [count-open-fields.jl](../../probe/count-open-fields.jl), and [field-read-costs.c](../../probe/field-read-costs.c) for the speed: such a read needs 2 to 10 ns, less than in Julia.

## 54. A field as a value is its name

**Built in [FieldName.gl](../../compiler/FieldName.gl) and [Machine.c](../../runtime/Machine.c)** by step 3 of [the same plan](../../plan/pending/a-field-is-found-by-its-name.md#16-the-design-of-step-3); the answer to a new name is step 5.
**The owner.** `getfield(x, name)`, `hasfield` and `fieldnames` work as in Julia. A name that stands beside its struct in the program holds the number. The answer to a new name lists each text and each symbol that is equal to the old one.

- **Why:** most names of fields in the paths of projectured stand there without a struct, and code compares them by name.
- **Rejected:** the number of the field as the value. It belongs to one struct.
- **Limit:** a name that code makes from parts is in no list. A running program keeps the old names in its data.
- **The run gets the names, and no code has them.** `fieldnames(Label)` asks the run process too. So a new name of a field compiles nothing, and repeats the tests that looked for the name or asked for all names. **Rejected: the names of now in
  the code of `fieldnames(Label)`.** Each function with such a call then compiles after a new name.
- **`hasfield(Label, :depth)` is `false`, and a deleted field is an error there.** The first one asks for a name that `Label` never had. The second one holds the number of a field that is gone, so the program means something that does not exist.
- **`fieldnames(typeof(x))` gives the tuple of Julia when only the run knows the type of `x`. The owner, 2026-12-23.** **Rejected: an array of symbols.** It is not equal to the tuple of Julia. **Rejected: no such call.** Most loops of the editor
  over the fields of a value have this form. [Decision 341](#341-a-name-of-a-field-in-a-loop-is-a-symbol-or-a-number) gives the type of a name in such a loop.
- **For a tuple, `fieldnames` gives the numbers of the parts,** as in Julia: `(1, 2)`.
- **`setfield!` changes no number,** as in Julia. **Rejected: the change of `x.size = 1.0`.** The program would then get another result than in Julia.
- **Where Julia has other fields than the language, the functions refuse the type:** a `Task`, a `Base.Condition`, and for `fieldtype` an exception of the language.
- **`getfield(x, 1)` and `isdefined(x, 1)` take the number of a field,** as in Julia. **The owner, 2026-12-25.** A number in the text beside its struct is the use of the field at this place. For another one, a wrong number throws the `BoundsError` of
  Julia. The record of a test keeps the names of all fields, whose text has their order.
- **Shown by:** [FieldNameTest.jl](../../test/FieldNameTest.jl) and [FieldNumberTest.jl](../../test/FieldNumberTest.jl) with stock Julia, [FieldNameServerTest.jl](../../test/FieldNameServerTest.jl) for the store and each kind of run, and the random comparisons `language` and `proof`.

## 55. A struct can say what its fields give

**Built in [OwnProperty.gl](../../compiler/OwnProperty.gl) for a use whose struct the compiler knows, and in [OpenProperty.gl](../../compiler/OpenProperty.gl) for each other one.** **The owner.** A struct can have its own `getproperty` and `setproperty!`, as in Julia. If it has a field with the name, the use still holds the number of this
field. If not, the use stays open.

- **Why:** a field of a document of projectured holds a cell, and `document.title` gives what the cell holds.
- **Rejected:** no such methods. Most uses of a document then need a change.
- **The compiler makes a code of the method for each name that a use has,** as it makes an exact code for a type. The owner approved this way on 2026-12-25. The name is a constant in the code, so the type of the result is that of this name, and a
  test such as `name === :selection` costs nothing. The caller holds a copy of the code, and the read needs no table.
- **Rejected: only a copy of the machine code.** The check of the method does not know the name then, so each result has the type `Any`, and the read looks for the field when the program runs.
- **Rejected: the name as a type parameter,** `Val{:title}`. The number of the field has no place in a type, so a new name would compile each user again.
- **A name that the struct does not have is an error at the edit when the method can never give a value for it.** The owner, 2026-12-25.
- **An open use calls the code for its name too.** The owner approved this on 2026-12-25. The run selects one of the codes for this name, one for each struct, and keeps the result in the table of selections. So the read needs less time than the
  same one in Julia.
- **Rejected: the ordinary code of the method for each open use.** It gets the name as a value, and needed three times the time of the code for the name.
- **The result of an open use has the type `Any`.** Each struct can say something else about the name, and a method that uses a property of another object could not have a type of its own else.
- **Shown by:** [OwnPropertyTest.jl](../../test/OwnPropertyTest.jl) with stock Julia, and [FieldNameServerTest.jl](../../test/FieldNameServerTest.jl) for the store.

## 56. The library is our own code, and only its hard parts are copies

**Built** for texts, characters and numbers in the folder [library/](../../library/) ([library.md](../package/library/library.md)); the other groups are **planned** in
[the language gets the values of Julia](../../plan/pending/the-language-gets-the-values-of-julia.md). **The owner.** A function of the library comes in when a program needs it, for the
kinds of values that the program gives it. Hard and stable parts are copies from Julia with their notice: the print of floats, functions such as `sin`, and dates. Each function has a test against stock
Julia with many random arguments.

- **Why:** projectured calls 1,394 methods of the library of Julia, and through them it reaches 7,137 with about 35,000 lines. `sum` of a list of numbers alone has 120 methods behind it. An agent that reads or
  changes a function meets all these layers.
- **Rejected:** a copy of the whole library. 206 of these methods also call the C code inside Julia, which Giulia does not have. **Rejected:** our own code for everything. The print of a float is easy to get wrong.
- **A kind of value that is missing** is an error, and never a wrong result.
- **Where it is, a proposal:** in a branch `library` of the store, and in git in the folder `library/`. A program starts from it, and gets a fix with `merge`.
- **Its definitions are things as all others. The owner, 2026-12-22.** A use holds the number of its thing, so a function of the library and an own function can have the same name, and
  the library needs no rule for names.
- **The classes, the cases and the widths of characters are tables of our own. The owner, 2026-12-22.** A script writes them from the functions of Julia. **Rejected:** the C library utf8proc. Each
  machine and each executable would need it, and another version of it gives other results than Julia.
- **Shown by:** [count-library.jl](../../probe/count-library.jl) and [count-library-calls.jl](../../probe/count-library-calls.jl) for the need. [library-in-own-code.jl](../../probe/library-in-own-code.jl)
  for the way: ten functions in 511 lines of our own code give the results of Julia for 220,000 random arguments, and need at most 1.22 times its time. Julia reaches 81 to 758 methods from
  each of these calls. [library-against-julia.jl](../../probe/library-against-julia.jl) compares them. The library itself has the kind `library` of
  [comparison/](../../comparison/compare.jl): its random calls of 54 methods gave no result that differs from Julia.

## 57. A small code fills in the keywords that a caller does not give

**Built** in [Keyword.gl](../../compiler/Keyword.gl) and [Selection.gl](../../compiler/Selection.gl). **A proposal.** A call goes to a slot that is named by the function and the set of keywords that the call gives. The code of this slot computes the default values and calls the body.

- **Why:** a new default value or a new keyword compiles no caller.
- **Rejected:** the caller fills in the values, because each caller then depends on them. **Rejected:** a list of names and values for each call, because each call must then look for names.
- **Cost:** one small code for each set. In projectured, 1,016 functions have 1,620 sets in 4,950 calls.
- **A default value of an argument before the `;`** gives the made slot `default f(Int)` for each count of values that a call can give. Its code
  computes the default values and calls the function with all values, so the call selects its method as in Julia. The text of no definition
  has this call, so the lists of callers name the callers of the slot as those of the selected method. The code is never copied into a
  caller. [Selection.gl](../../compiler/Selection.gl) makes its tree, and `list_call_methods` adds it to the methods of a call.
  A keyword that the call gives keeps the type of its value in this slot, so a wrong type is an error of the edit, and a number needs no memory. Only a closure has the type `Function` there,
  and a value that holds one the type `Any` (`hide_closure_type`). **Rejected:** the type of the closure, because the check of this slot then waits for the method of the closure, which waits for this
  slot. **Rejected:** the written type of the keyword for each value. When a more special method takes the call with all values, a number then goes into memory of its own: 188 instructions in place of 33.
- **The keywords** go to a slot such as `draw(String; size::Int)`, with the type of each value and the keywords in the order of the call, so
  a small code calls the body with a call of the same form. The definition stays in `draw(String)`, whose code is the small code for a call
  without keywords. The body is the slot with all keywords in the order of the definition and their declared types. Its check finds the
  errors of the definition, so the definition is checked once. The result type of the slot of a call gives the error of a keyword, such as ``error: draw(String) has no keyword weight``, so the caller reads no list of keywords.
- **A small code belongs to one method.** It calls the slot of the body of this method and selects nothing, so a method with an open argument has
  keywords as each other one. [Decision 144](#144-a-call-with-keywords-selects-its-method-when-the-program-runs) gives the calls that select when the program runs.
- **A made slot is blocked by its definition.** An agent reads and edits only definitions, so the obstacle of a function and the walk to an
  error name the definition of the method in place of a slot with keywords or of `default f(Int)` (`find_made_method`). The check of the
  definition covers each default value and the body, so the definition is not valid when a slot with keywords is not valid. Both servers take such a
  slot whose answer is not valid as blocked by the definition, also when its caller has a type from a written result type. Its errors are those
  of the definition, and it does not count as a blocked function.
  The code of `default f(Shape)` ends with a call that selects its method, and this can be another method than the definition. So when the code has no
  error of its own, the slot is blocked by the definition that the code needs (`find_blocking_method`), as a method of the language is. An example is a
  valid `f(Shape, Int)` beside an `f(Box, Int)` with an error: `f(Box, Int)` blocks each caller of `f(shape)`.
  This call can also have an error that no definition has, for example when it fits two methods (`has_own_errors`). The error then stands at the first line of
  the method with the default values, with the names of the arguments that the call leaves out, and only when a definition makes such a call. The walk to the error
  (`find_error_slot`) ends at this method, also when it calls itself. A place at each call was rejected: one error would then stand many times, and an edit of the
  method corrects it.
  A default constructor `new Row(Int)` is made from its struct, so the struct is its definition (`find_made_definition`). Its check finds no error that the
  struct does not have. Without this rule, the walk asked for the answer about the slot of the constructor. No other question asks for it when no valid
  function calls the constructor, so the answer of the edit stopped with a fault.
- **Shown by:** [count-keywords.jl](../../probe/count-keywords.jl) for the number of sets, the tests "Default values" and
  "Keywords" of [CheckerTest.gl](../../test/CheckerTest.gl), and
  `run_default_values` and `run_keywords` of [LanguageProgram.gl](../../test/LanguageProgram.gl), whose results in stock Julia are in
  [LanguageTest.gl](../../test/LanguageTest.gl). The test "an edit of a keyword compiles the body and the small codes, and no caller" of
  [LanguageServerTest.jl](../../test/LanguageServerTest.jl) shows what each edit of the table compiles. The random programs of
  [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl) have default values and keywords, and the comparisons `language`, `memory`,
  `printer` and `executables` run them. The test "a test that calls a slot with keywords or of default
  values is blocked by the definition of its method" of [NewServerTest.jl](../../test/NewServerTest.jl) shows the walk. For a default constructor, the test "a call that can
  select the default constructor of a struct with an error is blocked by the struct" of the same file shows it.

## 58. A float has the bits that it has in Julia

**Built** for the operations, `^`, `sqrt`, `round` and the print in [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [FloatArithmetic.c](../../runtime/FloatArithmetic.c) and
[FloatText.c](../../runtime/FloatText.c), and for `sum` in [sum.gl](../../library/library/sum.gl). **A proposal.** The compiler never changes the order of two operations with floats, and never joins them. The tests compare bits. **The owner, 2026-12-20:** two `NaN`s
are equal in a comparison with Julia, and a `NaN` with other bits shows in a count of its own.

- **Why:** an accepted program gives the result of stock Julia, and a result that is nearly equal hides other faults.
- **Cost:** a function of the library must add a list in the same order as Julia.
- **Rejected:** the same bits for each `NaN`. LLVM can swap the operands of an addition, so Julia itself gives `a + b` of two `NaN`s the bits of `a`, but `items[1] + b` the bits of `b`.
  [library-against-julia.jl](../../probe/library-against-julia.jl) found 661 such sums in 10,000.
- **The owner, 2026-12-20:** `sum` of floats has one order on each processor: the order of Julia with rows of 8 floats, as on a processor with AVX-512. So a kept result equals a new one on
  each machine. On a processor with AVX2, Julia has rows of 4 floats, and the result differs from Julia in the last bits.
- **The owner, 2026-12-22:** `sum(f, items)` adds one item after the other, in halves of at most 1,024 items, for each function `f`. Julia has no rule for it, because LLVM decides for each `f`
  whether it adds in rows. This order is that of Julia for a field of a mutable struct, as in the documents of the editor. For an `f` such as `abs`, the result can differ from Julia in the last bits.
  [library-of-arrays-times.jl](../../probe/library-of-arrays-times.jl) counts the orders. **Rejected:** rows of 8 for each `f`. For a field of a mutable struct, no list had the sum of only that order.
- **The C code joins no two operations either.** The run process is compiled with `-ffp-contract=off`, and it has its own exact `fma` and remainder, because
  the executable of `giulia build` loads only `libc`. [float-arithmetic.c](../../probe/float-arithmetic.c) compares them with the processor for
  30,000,000 random sums and remainders. [float-copies-against-julia.jl](../../probe/float-copies-against-julia.jl) compares the power and the print with
  Julia for 6,000,000 random floats each, and the print for each 997th bit pattern of `Float32`.
- **Rejected:** the width of a row of the processor that runs the program. It gives the bits of Julia on each machine, but a result that Giulia keeps on one machine could differ from a new result
  on another one.

## 59. A thread stops at a check

**Built** for the stop by a person ([decision 169](#169-the-tasks-of-a-program-share-one-thread-and-have-the-order-of-julia)) and for the time limit ([decision 291](#291-the-time-limit-of-a-run-ends-it-at-a-check)). The stop of more than one thread is **planned** in [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md). **The owner.** A thread looks for a
stop at the start of each function, in each loop, and when it takes memory. A short loop without calls looks after each 1,024 passes. The search for free memory, the backup, an update and the stop by a
person use the same places. A stop by a person is an `InterruptException`, and `disable_sigint` protects a part of the code. A check counts down a word of the thread, and a stop writes 0 into
the word (the owner, 2026-12-20, after the probe). The compiler checks at the start of a function only when the function calls a function, because a function that calls
none can not make the time between two checks long (a proposal of the assistant, which the owner accepted on 2026-12-20). [machine-code.md](../package/compiler/machine-code.md#the-checks)
has the places.

- **Why:** Julia can not stop code that computes. A thread in a long loop also holds each search for memory.
- **Rejected:** a signal that stops a thread at any instruction. An exception could then come in the middle of a change of a dictionary.
- **Cost:** a check in each pass makes a sum of integers 10 times slower. After 1,024 passes, it costs 0.02 ns for each pass, and other loops show no difference.
- **Shown by:** [stop-place-costs.jl](../../probe/stop-place-costs.jl), in Julia. [task-system.c](../../probe/task-system.c), in C: 4 threads that compute with a check after each
  1,024 passes stop in 1.2 µs in the median, when each thread has a processor of its own.

## 60. An instance keeps its background tasks

**Planned** in [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md#10-background-tasks-in-an-instance). **The owner.** All tasks stop for the copy before a request, and then they continue. When the request fails, the backup continues all tasks from the time of the copy. A task
that was inside a C function gets an exception there, and the answer names it.

- **Why:** a copy of a process has only one thread. After one request that fails, the editor would lose each watcher and each connection.
- **Rejected:** the tasks stand still during a request, because a request that waits for one never ends. **Rejected:** no backup while tasks run.
- **Limit:** what a task did outside of the process after the copy stays.
- **Shown by:** [task-copy.c](../../probe/task-copy.c). 100 copies continued 64 tasks each, with no wrong result. [task-system.c](../../probe/task-system.c): in 100 backups
  of an instance with 150 MB, each of 20 tasks in 11 states had the outcome of its state, and the tasks continued 0.35 ms after the failure in the median.

## 61. Each test is deterministic

**Built** by [decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement), [decision 169](#169-the-tasks-of-a-program-share-one-thread-and-have-the-order-of-julia), [decision 180](#180-a-test-has-a-clock-of-its-own) and [decision 193](#193-a-test-has-files-of-its-own). **The owner,** who asked if all tests can be deterministic. A test that reaches a process, the network or an environment variable fails, unless it declares
this. The system gives each test a fixed order of its tasks, a clock of its own and a fixed start for random numbers.

- **Why:** the store can then keep the result of nearly each test, and the report of a fault compares two runs that are equal but for the change.
- **Rejected:** only the tests change, and nobody checks them. A test can not order the tasks that the code under test starts. **Rejected:** a test with a clock or a second thread runs each time.
- **Limit:** a fault that needs two threads at the same moment needs `giulia test --threads`, which is **planned** with the threads and keeps no result.
- **The form of the declaration, built:** the statement `declares(outside_effect)` at the start of the test, with the reason in a comment
  ([decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)). It is built for
  the C functions, the fixed order of the tasks ([decision 169](#169-the-tasks-of-a-program-share-one-thread-and-have-the-order-of-julia)) and for the clock and the random numbers ([decision 180](#180-a-test-has-a-clock-of-its-own)).
- **Shown by:** [count-outside.jl](../../probe/count-outside.jl) for the need. [task-system.c](../../probe/task-system.c) for the order: 1,000 random programs with tasks, locks,
  channels and timers ran 10 times each, half of the runs while other work took the processors, and no run differed from the first one.

## 62. A file that a test reads is an input of its result

**Built** in part 3 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md), with the form of [decision 201](#201-the-record-of-a-test-holds-its-questions-about-files). **The owner.** The record of a test holds the path and a hash of what the test read. A list of a folder and the answer "it does not exist" are inputs too. Each run of a test has an empty
temporary folder, and what is in it is no input.

- **Why:** 107 of the 741 test files of projectured use files and nothing else from outside.
- **Rejected:** a test that reads a file runs each time.
- **Limit:** the system sees only files that the library of Giulia opens. A C library that opens a file is the outside.
- **An input is no effect.** The owner confirmed it on 2026-12-22 for a file that the test reads through the library, for the clock of the test, and for its random numbers. So such a
  test needs no `declares(outside_effect)` ([decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)).
- **Shown by:** [count-outside.jl](../../probe/count-outside.jl), [TestInputTest.jl](../../test/TestInputTest.jl).

## 63. The waits are our own code on the functions of Linux

**Built** by [decision 220](#220-a-task-waits-for-an-open-file-and-the-kernel-gets-the-list-at-each-wait). **The owner.** One list holds each task that waits for a timer, a process, a socket or a file. The functions of the library keep the names and the meaning of Julia.

- **Why:** the same code serves the tasks, the backup of an instance and the clock of a test.
- **Rejected:** the library libuv, which Julia uses. It gives each result through a call from C into Giulia, and its copy in a backup needs a special function.
- **Limit:** Linux only, as all of Giulia today.
- **Shown by:** [task-system.c](../../probe/task-system.c): `epoll_pwait2` with the time of the next timer, `pidfd_open` and `inotify`. A value to another task and back takes
  0.05 to 0.07 µs, and 1.28 to 1.38 µs in Julia.

## 64. A file of Giulia ends in `.gl`

**Built. The owner.** A file in the language of Giulia ends in `.gl`. So does the name of a group, because a group becomes a file in git. A file of Julia never has this ending.

- **Why:** Giulia moves away from Julia. While both languages are in the project, the ending says which one a file has.
- **Rejected:** the ending `.jl`, which each tool knows. It does not show whether stock Julia or Giulia compiles a file.
- **Cost:** no tool knows `.gl`. The files `.gitattributes` and `.vscode/settings.json` give it the colors of Julia on GitHub and in VS Code.
- **Shown by:** [BinderTest.jl](../../test/BinderTest.jl), where a group with another ending is refused.

## 65. LLVM and SQLite are the libraries of the system

**Built in [Library.jl](../../src/Library.jl). A proposal in the plan of [the system that needs no Julia](../../plan/pending/the-system-needs-no-julia.md).** The server takes the newest LLVM from version 20 to 23 that the
system has, or the file that the variable `GIULIA_LLVM` names. Another version is refused. When a library is missing, the server does not start, and the error names the package of Ubuntu.

- **Why:** Giulia needs no file of Julia for them, and each system brings them up to date.
- **Rejected:** files of our own for a download. Nothing that the probes measured needs them.
- **Why these versions:** the whole suite of the tests passed with each of them. The key of the machine code holds the version, so a new LLVM makes the code again.
- **The compiler itself** has machine code for each x86-64 processor. The list of the features of a processor is different in each version of LLVM, so a check of this list can be wrong. The compiler
  compiled its own source in 0.113 s with this code, and in 0.110 s with code for the processor of the machine (the median of 15 runs each).
- **Cost:** while the server is in Julia, its process has two copies of LLVM, because Julia has one of its own.
- **Shown by:** [LibraryTest.jl](../../test/LibraryTest.jl), and the plan for the runs with each version.

## 66. The command names the function that starts an executable

**Built in [Build.gl](../../server/Build.gl)** by step 2 of [a program becomes an executable](../../plan/pending/a-program-becomes-an-executable.md). **The owner.** `giulia build main 'count_words(Vector{String})' count-words` makes a file that calls this function with the
arguments of the command line. The function gives the exit code.

- **Why:** one program can give many executables, and no name of a function is special.
- **Rejected:** a function with the fixed name `main`. **Rejected:** `make_state` and `advance`, as in `giulia run`. They exist so that a running program can take an edit, and an executable takes none.
- **Shown by:** [BuildTest.jl](../../test/BuildTest.jl).

## 67. An executable has the same form of code as the tests

**Built in [Build.gl](../../server/Build.gl)** by step 2 of the same plan. **The owner.** A call goes through the program table, as in a test. The code is also for the same processor ([decision 183](#183-a-build-makes-code-for-the-processor-of-the-machine)).

- **Why:** the tests check the form of code that people run, and a second build compiles only what changed.
- **Rejected:** direct calls. Each proof must then cover two forms of code. [Decision 161](#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process) makes one exception.
- **Cost:** the compiler needs 5 to 6 % fewer cycles of the processor with direct calls, and 9 to 10 % fewer when LLVM also sees the whole program and no function has a mark. The small program of
  [call-speed.c](../../probe/call-speed.c) needs 9.8 to 10.3 ms with direct calls and 12.1 to 12.3 ms with the table.
- **Shown by:** [direct-calls.jl](../../probe/direct-calls.jl), for the cost, and [BuildTest.jl](../../test/BuildTest.jl): a second build after an edit of one
  function compiles one function.

## 68. An executable is the run process with a program behind its end

**Built in [Executable.c](../../runtime/Executable.c) and [Build.gl](../../server/Build.gl)** by step 2 of the same plan. **A proposal,** but for the libraries: that an executable uses the C libraries of the system is a decision of the **owner**. The small run process that `giulia` carries
([decision 99](#99-an-executable-carries-only-the-code-of-a-run)) looks at the end of its own file. When a program is there, it starts it.

- **Why:** a build needs no linker and no C compiler, and the run process comes from the same C files as `giulia`.
- **The libraries can lie beside the executable.** It looks for each C library first in the folder `lib` beside its own folder, and then in the system: `editor/bin/editor` looks in `editor/lib`. So a person can get
  one folder with all parts. The **owner** approved this on 2026-12-26 for the JSON editor, and the libraries of the system stay the rule. The linker writes the folder into the small run process as `$ORIGIN/../lib`, so the
  folder can move, and `giulia build` does nothing for it.
- **The entry has the older form `RPATH`,** which also holds for the libraries that a library in `lib` needs. This is a **proposal.** The newer form `RUNPATH` holds only for those that the program opens itself: SDL2_ttf then does not
  find its FreeType there. With the older form, `lib` also comes before the variable `LD_LIBRARY_PATH`.
- **Rejected:** a build that copies the libraries. Giulia can not know whether a library of the system or of a package is the right one.
- **Cost:** `strip` removes the program. A person must install the libraries that the program uses and that are not in `lib`. An executable in `~/tools` looks in `~/lib`, so a library with the same name there comes before the one
  of the system. The folder `lib` costs no byte in the file, and 2,200 of 200,000 instructions at the start, because Linux also looks there for the C library. Measured on 2026-12-26.
- **Shown by:** [program-in-own-file.c](../../probe/program-in-own-file.c), which needs 0.2 ms from start to end, and [BuildTest.jl](../../test/BuildTest.jl):
  the executable loads only the C library, and it runs in a container of bwrap that has only this library and its loader.

## 69. The store keeps all answers of the compiler

**Built in the server in the language**, by step 6 of [the compiler compiles itself](../../plan/pending/the-compiler-compiles-itself.md#which-answers-the-store-keeps):
the tables `states`, `records` and `readers` ([store.md](../package/server/store.md#the-store-of-the-server-in-the-language)). The server in Julia
keeps the answers in its memory. **The owner.** Each answer goes into the store with its record. `collect` keeps those that the program of a
branch uses.

- **Why:** a new server does not check the whole program again, and its memory holds only what it needs now.
- **Rejected:** only the answers that cost much time. The others are made again after each restart, and somebody must keep the list correct.
- **Cost:** space on the disk. After an edit of 10,000 functions and 20 edits, the answers and their index hold 9.2 MB of a store of 47.6 MB,
  on 2026-12-20 ([store.md](../package/server/store.md#the-disk-space)).
- **Shown by:** the random comparison `store`: the compiler makes no answer that its search finds in the store, and a new store gives each
  answer of the kept one.

## 70. Git has the program as text, with the numbers

**Built. That git has the text: the owner. The form of the files: a proposal,** in [the plan](../../plan/done/the-program-is-a-bound-database.md#the-files). A file for each group has the definitions, the file `numbers` has the long numbers, and
the file `hash` has the hash of all others.

- **Why:** a person reads the program on a web page of git, and another store gets the same things from it, not only things with the same names.
- **Why the hash:** git puts two changed texts together line by line. Both sides can be right, and the result can give a call another meaning. With the hash, git stops at each such merge, and `giulia merge` makes it.
- **Rejected:** the long numbers in the text. Nobody can read `wrap~k3f9a2m7qd`. **Rejected:** a driver for the merges of git, because each copy of the repository must install it.
- **Cost:** in a program of 10,000 functions, the file `numbers` has 16 % of all bytes, and the digits below the line have 5 %.
- **Shown by:** [SaveTest.jl](../../test/SaveTest.jl), and [ExchangeComparison.jl](../../test/ExchangeComparison.jl) with two servers that edit one program in two copies of a repository.

## 71. A save writes only over its own files

**Built. A proposal.** `giulia save` compares the files in the folder with the file `hash`. When they do not fit, it is refused and names the files that changed.

- **Why:** a person can change a file by hand, and git does not have this change yet. A save would destroy it.
- **A save that does not end:** it first writes into `hash` that it did not end, and the hash at its end. So the next save writes the folder again. An empty `hash` means the same,
  because a process can end after it opened the file and before it wrote the text.
- **Rejected:** a save that always writes, because nobody sees the loss. **Rejected:** a list of the saved files in the store, because the files can come from another machine.
- **Cost:** a save reads all files of the folder. This needs 0.4 ms for 100 files, and their hash needs 4 ms for 2.27 MB.
- **Shown by:** [SaveTest.jl](../../test/SaveTest.jl).

## 72. Each commit gets a program

**Built. A proposal.** `giulia load` reads a commit and all commits before it that the store does not know. Each one becomes a program that was made from the programs of its parents.

- **Why:** a merge needs the last common program of both sides. Without it, each difference is a conflict.
- **Why not all at once:** each commit is one change of the store, and the branch moves at the end. So a load that stops leaves the branch as it was, and the next one goes on from there.
- **Rejected:** only the programs at the two ends and at their last common commit. Then a later merge can need a commit that nobody read, and git can not have it any more.
- **Cost:** in a program of 10,000 functions, 36 ms for each commit in a history of 1,000 commits, and 0.7 kB in the store for each one.
- **Shown by:** [LoadTest.jl](../../test/LoadTest.jl) and [ExchangeComparison.jl](../../test/ExchangeComparison.jl).

## 73. A load compares what it made with all files

**Built. A proposal.** The load reads the files that changed. Then it prints the new program and compares each file with the one in git.

- **Why:** a plain name in a file that did not change can mean another thing after the change of another file. The comparison finds each such file, and no rule has to list the cases.
- **Why it is enough:** the files say all about a program but the keys of the places. So two programs with equal files have the same things.
- **The keys of the places** come from the programs that the commit was made from. After a merge of git, a thing that came from the second parent keeps the key that it had there. So
  `giulia merge` does not see it as a thing that moved.
- **Rejected:** a load that reads all files each time, because a program of 10,000 functions then needs about 0.5 s for each commit.
- **Shown by:** [LoadComparison.jl](../../test/LoadComparison.jl), which loads the files of random programs into other ones.

## 74. A query reads the things, and not files

**Built. A proposal, and the owner accepted the four queries and their forms.** `uses`, `list`, `compare` and `show` are functions of the compiler, in its own
language. The server only writes their answers as JSON.

- **Why:** of 10,492 steps in which agents read something, 31 % asked where a thing is used or defined. The compiler knows each use of each thing. So `uses` finds no comment, no other thing
  with the same name, and no part of a longer word, which a search in files gives too. [The plan](../../plan/done/the-tools-of-an-agent-are-functions.md) has the counts.
- **Why in the compiler:** the code of an agent will call the same functions. With the server in Giulia, only the lines that write JSON change.
- **The whole lines of a use,** and not only its place: an agent sees the arguments of a call, and needs no other request for them.
- **The limit of 10,000 characters** is for the memory of the agent. The answer says how many entries it left out, so an agent never takes a part for the whole.
- **`show` has no limit:** an agent that changes a cut text and sends it back would lose the rest of the definition.
- **A kept text for each definition:** a search in all texts prints only the definitions that changed after the last search.
- **Rejected:** a table of the words of all texts. The search in the 1.7 MB of text of 10,000 definitions needs 2 ms without it.
- **Cost:** the first search prints each definition. For 10,000 definitions this takes 0.15 s and 195 MB, which the compiler gives back when it starts again. Each later search looks at each definition, to see if its
  text is still right, and this is most of its time.
- **Shown by:** [QueryTest.jl](../../test/QueryTest.jl) and [QueryComparison.jl](../../test/QueryComparison.jl).

## 75. A whole text makes the program equal to it

**Built. That text is always a fallback, also for the whole program: the owner. The form and the rules: a proposal.** `show` prints the program with the line `# group motion.gl` before each group. `set --whole`
makes the program equal to such a text, so a definition that is not in it is deleted.

- **Why:** a large change of many definitions, or of their order, is one text and one request. An agent can make it with any tool that changes a text.
- **Why `--whole` is a word of the request:** the system can not know that a text is complete. Without the word, no text deletes a definition.
- **Why a line and not a word of the language:** stock Julia reads the text too, and the line is in no file of git, because each group has a file of its own there. The same line gives a plain `set` the groups of
  new definitions.
- **The refusals:** an empty text, and a whole program without the line of a group. A shell command that fails can make an empty text, and it must not delete a program. An agent that wants an empty group sends its line alone.
- **`--numbers`:** without its number, a definition with another name is a new thing, and each use of the old one gets an error. With it, the same text is a new name.
- **Rejected:** a text with the numbers as the normal form. An agent reads them in each definition, and needs them only for this one case.
- **Cost:** a definition can not have a comment that starts with such a line.
- **Shown by:** [WholeTextTest.jl](../../test/WholeTextTest.jl) and [WholeTextComparison.jl](../../test/WholeTextComparison.jl).

## 76. An edit runs the tests

**Built. For `set`, a proposal in the plan that the owner approved. For the three others, a proposal that the owner accepted.** `set`, `delete`, `bind` and `merge` store the program, run the tests that the edit
reaches, and put their results into the answer.

- **Why:** an agent wants the results after each edit. One request in place of two saves the agent a step of thought, which needs more time than the tests.
- **Why these four:** they can change the code of a test. `rename` and `move` can not, so they stay as fast as they are. A new name of a field can change what an open use finds
  ([decision 53](#53-an-open-use-of-a-field-keeps-its-name)), so a `rename` runs the tests when the program has such a use of the old or the new name ([decision 184](#184-a-check-says-which-open-uses-can-mean-a-field)).
- **Why the program is stored first:** nothing is lost when a test has no end or the agent ends the command. The exit code is 0 as soon as the edit is stored, because the edit is what the request wanted.
- **Rejected:** a program that is stored only when its tests pass. An agent then can not store half of a change, and another agent can not see it.
- **Cost:** an agent that makes many edits before it wants a result waits for the tests of each one. One text with all of them has no such cost.
- **Shown by:** [WholeTextTest.jl](../../test/WholeTextTest.jl).

## 77. Each request has a process of its own, which writes the store

**Built in the server in the language, for each command. A proposal** in [step 6 of the plan](../../plan/pending/the-compiler-compiles-itself.md#86-the-design-of-step-6). The server
makes a copy of itself for each request. The copy opens the store, reads only what the compiler asks for, and writes its edit in one transaction, which also moves the branch.

- **Why:** a request that ends in the middle wrote nothing, so the rule "completely, or not at all" needs no code. Requests work at the same time, and a server without requests has almost no memory.
- **The answer comes before the end of the transaction** (the owner, 2026-12-22): what an edit changed, the errors and the warnings. So a fault of the compiler in this answer changes nothing. The
  tests run after it, because their process reads the program from the store. The server in Julia makes this answer before it takes the lock of the store.
  - **Why:** each answer about the errors reads all errors of the program. After an answer that came behind the transaction, one fault left its edit in the store, and each later answer of the
    branch had the same fault.
  - **Cost:** the transaction holds the lock of the writes longer. In a program with 10,000 functions this is 0.02 ms for a usual edit, 194 ms while 10,000 functions are blocked, and
    248 ms for the first `set` of all functions.
  - **Rejected:** an answer that says that the edit is in the store and its report has a fault. The later answers still stop.
  - **Rejected:** a move of the branch back after a fault. Another agent can have made an edit in between.
- **Why the store gives the questions one at a time:** an edit of one definition reaches about 50 questions of a program with 10,000 functions. To read the 120,000 questions of such a program needs much more time and memory.
- **When another agent was faster:** the transaction sees that the branch has another program. The request cancels the transaction, opens the new program, merges its edit into it, and writes again.
- **The keeper** is the one process that stays: a copy of the server that holds the store open and brings the log of SQLite into the database after each pause of 10 s.
  - **From 64 MB on,** it does this at once, and makes the log empty with `wal_checkpoint(TRUNCATE)` after `wal_checkpoint(PASSIVE)`. **A proposal** of the assistant. With `PASSIVE` alone, the log has no limit while
    edits come without a pause: 110 to 476 MB in 30 s, because a newer edit is always there when the work ends.
  - **Rejected:** only `TRUNCATE`. It keeps the writers out while it copies the whole log. After `PASSIVE`, only a few pages are left.
  - **Rejected:** `TRUNCATE` with the wait of the requests, 10 minutes. One request with a long test then stops each edit until its end. The keeper waits 0.1 s and tries again after 64 MB more: beside such
    a request, one edit waits 0.12 s for each 64 MB of the log, and the count of the edits in 30 s stays the same.
- **A process that gets `SIGKILL`** in its transaction leaves the store as it was before. A request, a compile process, the process of the tests, the copy that makes the message of a run, the
  copy of `load` for a commit and the keeper each end alone, and the answer of the request says why.
- **Rejected:** a server that holds each program in memory and is the only one that writes, as the server in Julia. It needs about 100 kB for each function, and a fault in one request can stop all others.
  Each copy for a request would also copy the table of pages of all programs: a copy of a process with 1,320 MB, which is 8 programs of 10,000 functions, takes 40 to 59 ms ([decision 94](#94-a-holder-keeps-the-newest-program-of-a-branch)).
- **Cost:** a request that reads the whole program, such as `show` of all of it, reads each thing from the store: 193 ms for `show main` with 10,000 functions. [Decision 94](#94-a-holder-keeps-the-newest-program-of-a-branch)
  plans a holder for each branch, which keeps this program in memory.
- **Shown by:** [ServerComparison.jl](../../test/ServerComparison.jl), which compares the answers and the stores of the two servers, the probe [store-requests.c](../../probe/store-requests.c), and the
  testsets "a process of the server that gets SIGKILL stops only its own work" and "a copy of load that gets SIGKILL stops the load, and the store keeps each program whole" of
  [NewServerTest.jl](../../test/NewServerTest.jl). They kill each kind of process, and a process that holds the lock of SQLite for a write. The test "a fault in the answer of a request changes no branch" of
  the same file and of [ServerTest.jl](../../test/ServerTest.jl) puts a fault into the answers of `set`, `merge` and `load`, and in the server in the language into that of `evaluate` too.

## 78. A check is apart from its program

**Built in the server in the language. A proposal** in the same step. A check holds what the compiler found for a program. It names its compiler, as a hash of the versions of the functions of the compiler and of
its settings.

- **Why:** the same program gets other answers when the compiler, its settings or a library of C changes. A branch that gets an old program back finds its old check.
- **Another compiler:** a request that opens a program with a check of another compiler finds each answer again, and writes a new check with a line of its own.
  The new line gets each input of the program, also one that no answer asks for: the source and the name of each thing, the constants, and the methods of each
  function and of each struct. A later edit reads them there.
- **The check of an edit starts at the program before the edit,** so the request can ask for the answer before the edit, such as the old result type of a function.
- **Rejected:** answers that belong to the program. A new compiler then must change old programs, or the store loses what the old compiler found.
- **Cost:** the first request after a new compiler checks the whole program.
- **Shown by:** [ServerComparison.jl](../../test/ServerComparison.jl), which starts the server again with other settings, and the testset "a struct keeps its methods
  when the server checks a program again with other settings" of [NewServerTest.jl](../../test/NewServerTest.jl).

## 79. A program that runs learns of a new program from a file

**Built in the server in the language, for `run`. A proposal** in [step 6 of the plan](../../plan/pending/the-compiler-compiles-itself.md#86-the-design-of-step-6). The request of `run` is a copy
of the server that stays with its client. No request knows the others, so a request that adds or moves a branch tells them through the file `news` in the folder of the store.

- **The news:** after its commit, a request that added or moved a branch writes one byte into `news`. Each run waits for a change of the file with `inotify`, reads the program of its branch, and sends
  a message when the program is new. A run that missed a change sees the newest program at the next one, because it reads the branch and not the news.
- **The message** comes from a copy of the request, with a connection of its own. A fault in the copy gives the line `{"program": …, "refused": "a fault in the server: …"}`, and the program runs on.
- **A branch with a program that runs:** each run holds a shared lock of a file for its branch in `runs/`, which has the hash of the name of the branch. `delete-branch` takes the lock alone without
  a wait, and refuses when it can not. A run that starts takes its lock first, and then reads the store again, so it never runs a branch that a deletion took away.
- **Rejected:** a list of the runs in the server process. The server would then know the requests, and a fault in it would end each run.
- **Rejected:** a row in the store for each run. A run that ends with a fault leaves its row, and a lock of a file ends with its process.
- **Cost:** each edit that moves a branch wakes each run, also the runs of other branches. Each of them then reads one row.
- **Shown by:** the test "a program runs, takes each new program of its branch, and refuses another state" in [NewServerTest.jl](../../test/NewServerTest.jl).

## 80. The code file has a number, and `collect` writes a new one

**Built in the server in the language, for `collect`. A proposal** in [step 6 of the plan](../../plan/pending/the-compiler-compiles-itself.md#86-the-design-of-step-6). The server in Julia
knows each process that can call a block, because it has them in its memory, so it gives a free place to new code. No request of the server in the language knows the others, so no
request can know whether another one still calls a block.

- **The number:** the table `code_file` has the number of the code file: `code-1`, `code-2`, and so on. A block keeps its place until `collect` writes a new file.
  While an instance lives, `collect` writes none ([decision 213](#213-collect-keeps-the-code-file-while-an-instance-lives)).
- **A request** reads the places of its blocks and the number of their file in one state of the store. It opens the file with a shared lock (`flock`), and holds the lock until its end. So the
  processes that it starts can open the file by its name. When `collect` took the file or a block away after this state, the request gets its code again in a newer state.
- **`collect`** writes the blocks that stay into a new file, one after the other, and gives the store the new number and the new places in its transaction. After its transaction, it deletes
  each older file whose lock it gets alone without a wait. It deletes a file while it has this lock, so a request that gets a shared lock of a file without a name knows that the file is gone.
- **A program that runs** takes a new file only with a new program of its branch. The message then names the file, gives an entry for each slot that the run can call, and the place of the code
  that calls `advance`. Until then its old file stays. The line of the message names only the functions whose block has another key.
- **Rejected:** one file `code`, which `collect` replaces. A request whose state of the store is older than the replacement reads a block that `collect` took away.
- **Rejected:** the blocks that stay at their old places in the new file. The file then never gets smaller, and a request must read all its places in one state anyway.
- **Cost:** a `collect` that writes a new file copies each block that stays. A program that runs keeps one old file until the next program of its branch.
- **Shown by:** the tests "collect deletes what no branch and no save needs", "a program that runs keeps its code file until it takes a new program" and "requests that run tests give
  good answers while other requests collect" in [NewServerTest.jl](../../test/NewServerTest.jl). The tests do not reach the repeat of a request whose block went away.

## 81. A seed is the code of a server with the slots of the store that wrote it

**Built in [Seed.gl](../../server/Seed.gl). A proposal** in [step 3 of the plan](../../plan/pending/the-system-needs-no-julia.md#11-the-design-of-step-3). A seed is three
files: `code` with a block for each function that `make_state()` and `advance` reach, in the order of their slots; `table` with the header and the slot and
place of each block; and `source`, a text with the hash of the program, of the compiler and machine that made the code, and of the code that makes a block, and
then a line for each function of the compiler.

- **Why:** a block holds the numbers of the slots that it calls, so a seed must keep the numbers of the store that made the blocks. The server of the seed
  has a program table of its own, so these numbers do not meet those of another store.
- **The functions of the compiler** are those of the groups whose names start with `compiler/`. A line has the name as `show` writes it and the hash of
  the text for LLVM with the numbers of the slots, so two stores give one program the same lines and the same bytes.
- **Rejected:** a line with the name of the slot and the answer `ASK_CODE`. Both have the long numbers of things, which each store draws in another way.
- **Rejected:** the files `parts` and `block-source` beside the other two. The plan asks for three files, and the text of `source` holds both.
- **Shown by:** "the seed in git starts a clone of this commit" in [CloneTest.jl](../../test/CloneTest.jl), where `write-seed` writes the three files of the store.

## 82. A clone compiles its server until the compiler gives its own code

**Built in [Seed.gl](../../server/Seed.gl) and [Server.c](../../runtime/Server.c). A proposal** in step 3 of the plan. `runtime/Server.c` takes the code from the
folder `server` of the store, and else from the folder `seed` beside the program `giulia`. When the store has no own code, and the folder of the program
has `server/groups`, a copy of the server gives the branch `server` the files that this list names, and writes the seed of this branch into the folder
`server` of the store. Then the server starts again with this code. When the compiler that made the code has another hash than the new one, the new one
compiles the branch again. When the result has the same bytes, the server is ready. Else it starts one more time, and the third result must have the bytes of
the second one.

- **Why:** the seed is older than the source, and an old compiler can make other code than a new one, also when both are correct. A compiler that is equal
  to the one that made its code gives the same code again, so the hash of the maker saves this compile.
- **A store with the branch `server`** reads nothing from the clone after its first start. Step 7 of the plan of the compiler gives this branch its updates.
- **One write stores the program and makes the branch.** A first start that ends early leaves no branch, and the next start is a first one. **The owner.** Rejected: an empty branch that an
  edit fills. A start can not know an empty branch that waits for its edit from one whose process ended.
- **A start fills an empty branch `server`,** and writes a line that says so, because the server does not start with it and no command can delete it. **The owner.**
- **`server/groups`** names the files of the server, because two files of `compiler/` are only for the compiler in Julia. A rule about the names would guess this.
- **The version of the run process** is the same in a clone and in the server that wrote the seed, because `compile.sh` computes it from the sources
  ([decision 141](#141-the-result-of-a-test-holds-on-each-kind-of-processor-but-not-when-c-gets-or-gives-a-float)).
- **Rejected:** a start that compares the source of the clone with the program of the seed, and compiles nothing when both are equal. A start then never
  shows that the seed can compile the source.
- **Cost:** the first start of a clone compiles the whole server one time, or two times when the seed has another compiler. The second probe of step 3
  needed 4.4 s on two cores for one time, and 8.6 s for two.
- **Shown by:** [CloneTest.jl](../../test/CloneTest.jl): "the seed in git starts a clone of this commit", and
  [CloneErrorTest.jl](../../test/CloneErrorTest.jl): a source with an error, which stops the start with the error, a first start that ends early, and an empty branch.

## 83. The server and a seed have the code of each x86-64 processor

**Built in [Code.gl](../../server/Code.gl). A proposal** in step 3 of the plan. The store keeps two machines: the one of this processor for the tests and the
runs, and the one of each x86-64 processor for the code of the server and of a seed. A block has its key and its machine, as before.

- **Why:** a seed in git must run on each x86-64 processor, and the server can then copy its own code into a seed. Step 2 of the plan measured the difference:
  the compiler compiled its source in 0.113 s with the general code, and in 0.110 s with the code for this processor.
- **Rejected:** the code of this processor for the server of a store. `write-seed` would then compile the whole server again.
- **An executable is another case:** [decision 183](#183-a-build-makes-code-for-the-processor-of-the-machine) gives it the code of this processor.

## 84. Only the server in the language writes a seed or an executable

**Built in [Seed.gl](../../server/Seed.gl) and [Build.gl](../../server/Build.gl). A proposal** in section 14 of
[a program becomes an executable](../../plan/pending/a-program-becomes-an-executable.md). `giulia write-seed` and `giulia build` are commands of the server
in the language. Both select the functions that a start function reaches, and both write their blocks with the same function, `make_code_image`. The server
in Julia refuses both commands.

- **Why:** the system moves away from Julia, and a second form of the same work in Julia must then go away again. With one form, the seed and the
  executable can not give other bytes for the same program.
- **Rejected:** both commands in both servers. The comparison of the two servers would then need a test for each one.
- **Shown by:** [BuildTest.jl](../../test/BuildTest.jl): the server in Julia answers `only the server in the language builds an executable`.

## 85. The test runner counts the memory of a process as `Pss_Anon`

**Built in [Workers.jl](../../test/Workers.jl). A proposal** in step 3 of [the system needs no Julia](../../plan/pending/the-system-needs-no-julia.md#12-what-step-3-gave).
The runner reads `Pss_Anon` of `/proc/<pid>/smaps_rollup` for each process of a test file. A page that many processes share counts in each one only for
its part.

- **Why:** a fork shares the pages of its parent until one of them writes a page. The copy that compiles the server has 1.27 GB and forks two processes. The
  old measure counted 3.8 GB, while the group of the job used 1.4 GB, so the runner stopped a file that was under its limit.
- **Rejected:** `resident - shared` of `/proc/<pid>/statm`, the measure before. It counts a shared page in each process that has it.
- **Cost:** one read of `smaps_rollup` takes about 0.4 ms, so the runner reads it only for the processes of the test files.
- **Shown by:** a file of [WorkersTest.jl](../../test/WorkersTest.jl) that forks three copies after it fills 320 MB. It passes under its limit of
  700 MB, and it failed with the old measure.

## 86. A request of an instance is a function

**Built in the server in the language**, by steps 4 and 5 of [the plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md)
([Request.gl](../../compiler/Request.gl), [instance.md](../package/runtime/instance.md)). **That an instance is like a REPL: the owner. The form: a
proposal.** The arguments of the function are the variables of the instance. Its result is the value of the last expression, with each new variable.

- **Why:** the language has no global state, and the compiler checks a request as each other function. An error in the types is found before the code runs.
- **Rejected:** global variables, as in the REPL of Julia. A function that reads one depends on more than its arguments, and the compiler could not check it
  alone.
- **Cost:** a request holds no definition. A function that an agent needs only for some requests goes into the branch, and the agent deletes it later.

## 87. The tools are a program of their own

**Built** in step 6 of [the plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md). **Few commands and the same functions in
code, and the merge into the program of an instance: the owner. The form: a proposal.** The functions of the tools are a program of Giulia in the
folder `tools/`, which a store keeps as the branch `tools`. An instance runs a stored merge of the program of its branch with this program. Each tool
sends the words of its command to the server, which answers it with the code of the command.

- **Why:** the program of an agent names no tool, so a new version of the tools changes no program. A command and code go through the same code of the
  server, so they give the same answer. A process runs one program, and Giulia joins programs only by a merge.
- **A `start` that fails leaves no instance,** and the first one makes the branch `tools` in one write with its whole program. When the branch has not the tool that the first request calls, the
  error names `giulia delete-branch tools`. **The owner.** Rejected: a start that fills an empty branch `tools`. An agent can change this branch, and a command can delete it.
- **Rejected:** the tools in the program of each agent. Each program then has a copy, and a change of the tools is an edit of each program. Also
  rejected: a second program in which the compiler looks for a name. That is a module system, and each part that reads a thing would read two programs.
- **Cost:** a request binds a name in the merge. When the program of the agent and the tools both have the name, the request is refused, and the agent
  writes the number of the thing that it means. The store keeps a merge for each program that an instance runs. One table that gives each command its
  function, with the help from it, needs functions as values, so it comes after this plan.

## 88. An edit by code waits for the end of the code

**Built** in step 6 of [the plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md). **That a request takes effect completely, or
not at all, and that an edit by code is merged as `set` merges it: the owner. The form: a proposal.** The copy of the holder holds the program that
the code of a request changes in memory. When the code ends well, it stores one program and moves the branch, and then tells the instance to keep its
new variables.

- **Why:** a change in 40 places is one edit, with one check, one compile and one run of the tests. When the code stops at the 25th place, the branch is
  as it was.
- **Rejected:** an edit for each change. A request that stops then leaves a half-done program, and each change costs a check.
- **Cost:** when another agent changes the branch while the code runs, the edit is merged into the newest program, and fails only on a conflict. Then
  nothing takes effect, also not the variables. The instance waits for the word of the copy after its answer, and when the instance or the copy dies
  before the word, the instance ends, because nobody knows whether the edit took effect.

## 89. An executable takes the half of the addresses that a limit gives

**Built in [Executable.c](../../runtime/Executable.c). A proposal** in section 17 of
[a program becomes an executable](../../plan/pending/a-program-becomes-an-executable.md). The region of an executable has the size of the memory of the
machine, and it reserves only addresses. When the system gives fewer addresses, because of `ulimit -v` or of the strict count of
`vm.overcommit_memory = 2`, the start halves the size until a map works, and then takes the half of this size.

- **Why:** a person can start the file under a limit, and the program must run there too. The other half is for the stack, the C libraries and the
  memory of C.
- **Rejected:** a region with a fixed size, such as the 4 GB of a test. A large program then stops on a large machine.
- **Rejected:** a size from `RLIMIT_AS` alone. It does not see the strict count of the system.
- **Shown by:** [BuildTest.jl](../../test/BuildTest.jl): under `ulimit -v 1000000`, a file prints its line, and a file that fills its memory ends with
  the message of the memory.

## 90. The slot of a type holds the description of the type

**Built for the search for free memory. A proposal** in [step 2 of the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#16-the-design-of-step-2). The search must know
the size of each value in a page and the place of each pointer in it.

- **The description** is a list of numbers of 8 bytes: the kind (a struct that can change or a box, an array, a text, or an abstract type), the size of a value or of one element, the count of
  the pointers, the place of each pointer, and the abstract types above the type: their count, and then their type numbers. A struct that can not change lies inside another value, so it
  adds its places to those of the value. Its own description is that of its box ([decision 100](#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)).
- **A type with an error** has the description of an abstract type, because no value of it can exist. A valid struct can name it: a field that is an address needs
  only the names of its types. The code that needs the number of such a struct, as `x isa Holder` does, reaches the description of each type that the struct names.
  The error can be a limit of a type parameter or a type above that has no description itself. Such a limit is `Any` in the description, and such a type above is not in it.
- **The block of elements:** the 8 bytes before it hold the number of the type of the array as a negative number, and the next 8 bytes how many elements have room. So each block in a page says
  what it is.
- **How it reaches a process:** the compiler answers the question of the code of the slot `type X` with a constant in a text for LLVM. LLVM computes each offset. The servers treat the slot as
  a slot without a definition, as the slot of a C function. So no new kind of block and no new question exists. `collect` keeps the block of each C function and each
  description that a function of a branch needs; the server in the language reads them from the `called_slots` of the answer about the function.
- **Rejected:** a table of the descriptions that the server writes apart from the code. The server would need to know the layout of each type, which only the compiler knows.
- **Cost:** a block for each type that a program makes, and 16 bytes more for each block of elements.
- **Shown by:** the check of the memory, which each run process of the tests does after each call that ends, when `GIULIA_CHECK_MEMORY` is set. It walks the whole region and checks each value
  and each pointer against the descriptions. The comparisons `servers` and `store` of [run-comparisons.jl](../../test/run-comparisons.jl) show that both servers keep the same blocks.
  [NewServerTest.jl](../../test/NewServerTest.jl) runs tests that need the description of a struct with a type that has an error.

## 91. A run keeps its values in pages, and a search frees each page without a live value

**Built for the runs of `call_function`. The pages, the roots on the stack, the clear of a page and a limit of bytes between two searches: proposals** in
[section 5 of the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#5-the-search-for-free-memory), which the owner approved. The owner put the
search first on 2026-12-18. **The other points: proposals** in [section 16](../../plan/pending/the-program-gets-its-memory-back.md#16-the-design-of-step-2).
A run of a test, of a program that runs or of the server in the language keeps its values in pages of 64 KB. A search marks each value that the run
can reach, and frees each page without a marked value.

- **Why pages:** a page without a live value goes back as a whole, so the search needs no list of free places, and the code keeps its short way to
  memory: a pointer that moves through the room of a page.
- **Why the words of the stack:** the code has no map of the places of its pointers on the stack. So each word that can be an address counts. This is
  never wrong, but it can keep a dead value alive. A word that points exactly to the end of a value counts, because LLVM can keep such an address.
- **Why the marks of the last search:** a page that got no values after the last search has dead values between live ones. A word finds its value by
  the marks, so a word that points into a dead value counts for nothing.
- **Why a search clears only the marks of the pages in use:** `free_pages` clears the marks of a page when it frees it, so the marks of a free page are
  clear. The pages up to the last one in use include the room that the run takes until the next search, and a copy of the process shares the marks
  with it. A clear of the marks of all these pages gave a copy that shares 142.6 MB of live values 6,260 kB of its own in part 5 of the plan, and a
  clear of the pages in use 2,424 kB. The owner agreed on 2026-12-19.
- **Why a walk over the marks of a page reads 64 bits at a time:** a page has 8,192 marks, and most of them are clear. The moves, the corrections and
  the check visit only the marks that are set. A test of each bit took 6 ms of 139 ms in a run of the compiler with one search. The owner agreed on
  2026-12-19.
- **Why a page is cleared before its use:** the code makes the block of elements before the array. A search between the two sees the block, whose
  elements the code did not write yet. So these places must be 0.
- **Why a block counts with all its room:** the code can hold the address of the elements in a register, without the array. The search then does not
  know the count. A place behind the last element holds 0, or a value that each search kept, so it is always a value.
- **Why `allocate` of the machine chooses the form:** a traced run pairs the values of its two runs by their places, and the compiler in the process
  of Julia gives its region back as a whole. So these runs keep one region, and the compiler writes the same code for all runs.
- **Why the setting of the tests counts the live values too:** a search after each 100 values costs as much as the live data. The server in the language
  has much live data, so the tests would take a time that grows with its square. With the rule of the bytes, all searches together cost about as much
  as the new values.
- **Rejected:** a new value in a free place between the live values of a page. A word of the stack could then not find its value by the marks.
  [Decision 92](#92-a-search-moves-the-values-of-each-nearly-empty-page) moves the live values out of a nearly empty page in place of this.
- **Rejected:** a search in a traced run or in the compiler in the process of Julia, for the reasons above.
- **Cost:** a run that takes less than 64 MB has no search ([decision 162](#162-the-next-search-starts-after-32-times-the-bytes-that-live-from-64-mb-to-256-mb)). A page that a run uses again costs a clear: 8 ms for 256 MB, as step 1 of the plan measured.
  With a search after each 100 values and the check after each call, the 31 test files took 93.9 s in 2 processes. Before the pages, with the check
  only, they took 91.9 s.
- **Shown by:** the test "the limits of a run" of [LanguageTest.jl](../../test/LanguageTest.jl), in which a function makes 20 MB of short-lived values
  in a run of 1 MB; all test files and eight kinds of the random comparisons with the two settings of [Setup.jl](../../test/Setup.jl), whose check walks
  each value that can live after each call. A function that makes 100.7 GB of short-lived values in a run of 1 GB, without the settings, gives the right
  result in 6.1 s with its compile, after 375 searches.

## 92. A search moves the values of each nearly empty page

**Built for the runs of `call_function`. The rule of half a page, the fixed pages and the limit of a quarter of a small region: proposals** in
[section 16 of the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#16-the-design-of-step-2). A program that keeps each 100th
value keeps one value in each page, so the frees of [decision 91](#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value)
give no page back. After the frees, a search moves the values of each page with less than half of its bytes alive into free pages. The 8 bytes before
an old value hold its new address. Then the search corrects each pointer of each marked value, and frees the emptied pages.

- **Why a page that a word of the stack points into does not move:** the search does not know if a word of the stack is a pointer or a number. So it
  can not change the word. Such a page stays where it is, and no word of the stack needs a correction.
- **Why the frees come first:** a free page then takes the moved values, and a dead page never moves.
- **Why less than half of a page:** a page that is more than half alive gives back less than half a page for a copy of more than half a page. The last search before a run stops chooses its pages in another way
  ([decision 277](#277-the-last-search-before-a-run-stops-empties-a-row-of-pages)).
- **Why a write only where a pointer changes:** a page with no moved value then stays clean, so a copy of the process shares it.
- **Why at most a quarter of the region:** with the limits of [decision 162](#162-the-next-search-starts-after-32-times-the-bytes-that-live-from-64-mb-to-256-mb) alone, a small region is full before its first
  search, so no page is free for the moves.
- **Rejected:** a move of each live value at each search, as a copy of the whole memory. It writes each live page at each search.
- **Rejected:** a list of the pages that point to a moved value. The search walks the marked values in any case.
- **Cost:** with each page moved at each search, the 31 test files took 98.5 s in 2 processes, against 93.9 s without the moves. A program with few
  moves pays a walk of the marked values.
- **Shown by:** the test "the limits of a run" of [LanguageTest.jl](../../test/LanguageTest.jl), in which a function keeps each 100th value of 20 MB in
  a run of 1 MB, and gives the right result also without the settings; all test files and ten kinds of the random comparisons with the three settings
  of [Setup.jl](../../test/Setup.jl). With `GIULIA_MOVE_ALL`, which moves each page that can move, the tests made 27,137 searches in 1,235 processes.
  One process emptied 11,311 pages, and at most 18 pages of one search did not move because a word of the stack pointed into them.

## 93. `fix_address!` and `free_address!` are functions that the compiler knows

**Built in [compiler/](../../compiler/) and [Machine.c](../../runtime/Machine.c). The owner decided on 2026-12-18** that both are functions that the compiler
knows, with a helper in the machine, and not functions of the library. **The list with a count, the fault, and the block of an array: proposals** in
[section 16 of the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#16-the-design-of-step-2). When C keeps the address of a value
after its call, the program calls `fix_address!(x)` before, and `free_address!(x)` later. The machine keeps a list of the fixed values with a count for
each. A search marks each fixed value, and its page does not move.

- **Why the machine:** the code reaches the memory only through the machine, as `allocate`, `grow` and `make_text` do. Each machine has the same two
  functions, and only the search of the pages reads the list. In a region nothing moves or becomes free during a run.
- **Why the compiler knows them:** the compiler knows the exact type at the call, so the checker refuses a value without an address, such as a number.
  Julia refuses such a value in `pointer_from_objref` too.
- **Why a count:** two parts of a program can fix the same value, and each one frees it when its C function does not need it any more.
- **Why the page of the block of an array:** C gets the address of the elements of an array, which lie in a block of their own.
- **Why `free_address!` of a value that is not fixed ends the run:** it shows a fault in the code that talks to C. Stock Julia gives the same message
  with `error`.
- **Rejected:** a function of the library with `x::Any`, which calls the run process with `ccall`. It needs `Any`, which part 2 of step 2 of the plan
  of the calls adds. It is a second path to the memory, which the compiler in the process of Julia does not have. And it gives a number a box, which the
  program fixes, while C never sees this box.
- **Cost:** two names of the language, so the numbers of the names after them change. A store keeps its slots by their text, so no store changes. Two
  fields of the machine. Stock Julia gets the two functions in each module of a program, from [StockJulia.jl](../../test/StockJulia.jl).
- **Shown by:** the test "C functions" of [LanguageTest.jl](../../test/LanguageTest.jl), in which a C library keeps the address of bytes while the
  program makes 2 MB of short-lived values, and each search moves each page that can move; a free of a value that is not fixed; the messages of the
  checker and of the reader. In this test the array and its elements lie in one page, and a word of the stack that holds the array keeps the page at
  its place. [Decision 96](#96-a-value-whose-address-c-saw-does-not-move) shows the move with the elements in another page.
- **A `ccall` fixes too:** [decision 96](#96-a-value-whose-address-c-saw-does-not-move) keeps a value at its place after C saw its address, so a Julia
  program needs no `fix_address!`. Both functions stay for an address that C gets in another way, and to end a fix.

## 94. A holder keeps the newest program of a branch

**Built in** [Holder.gl](../../server/Holder.gl), with [the plan of the holder](../../plan/done/a-holder-keeps-the-program-of-a-branch.md). **The owner**, who decided that each request of a branch starts from the program of a holder, that the
request that wrote a new program becomes the holder, that each branch has a holder of its own and the server none, and that a holder answers each read
itself while each edit runs in a copy of it. The owner also agreed that `test` and `explain` run in a copy, that an agent that leaves
during a read ends the holder, and when a holder searches for free memory. The other parts are proposals in the plan. A holder is a copy of the server that keeps the newest program of its
branch in memory, as [decision 7](#7-a-holder-exists-for-what-it-prepared) says for what a holder prepared. The server reads the command and the branch of a
request with `MSG_PEEK`, and gives the connection to the holder of the branch with `SCM_RIGHTS`. A holder makes the copy for an edit with
`clone(CLONE_PARENT | CLONE_PIDFD)`, so the server watches each copy as each request now.

- **Why:** a request that reads the whole program reads each thing from the store ([decision 77](#77-each-request-has-a-process-of-its-own-which-writes-the-store)). Step 1 of the
  plan measured the requests with 10,000 functions as copies of a holder: `show main` took 18.7 ms in place of 192.9 ms, and `list main` 8.6 ms in place of 90.3 ms.
- **Why each read in the holder itself:** a copy of a process with 170 MB takes 1.6 ms. With the pages that the read writes, the copy had about 70 % of the 16.5 ms
  of `list main position`. And what a read keeps in memory, such as the printed text of each definition, stays for the next read.
  With 10,000 functions and a machine with 55 busy tasks on 32 hardware threads, `list main` took 93.5 ms in a copy of the holder and 2.6 ms in the holder itself.
- **Why `test` and `explain` in a copy:** they run code of the program, which can run for a long time, and all other requests of the branch would wait for it.
- **Why a holder waits for no agent:** one agent that sends or reads slowly would stop the requests of all others. A copy of the holder answers a request
  whose arguments are not there yet, and it sends the rest of an answer that the agent does not take.
- **Why an agent that leaves ends the holder:** a read without an end must stop nothing else. The next request makes a new holder, which took about 340 ms
  with 10,000 functions.
- **Why a fault in a read drops the program of the holder:** the fault can leave the program in memory half changed.
- **Why each edit in a copy:** a request takes effect completely or not at all. A refused edit ends its copy, and the holder does not change. An edit in the
  holder itself would have to undo what it changed in memory, and an edit with errors is common.
- **Why the readers and the marks of the answers in memory:** as a copy of a holder that an edit made, an edit of a function that all others reach took 35.2 ms,
  and 45.3 ms without a holder. A third of it was the marks: the copy wrote them into 56 MB of pages of the holder, which the system had to copy first. As a copy
  of a holder that a load made, the edit also read the readers of each answer from SQLite, and took 64.3 ms in place of 54.5 ms. With the state of each
  question in one list of bytes of the program, the edit in a copy of a holder that an edit made took 29.1 ms, and 47.4 ms without a holder, at a load of 7.2.
- **Why the copy of an edit takes the written program as the one in the store:** the memory of a program keeps what the store had before the edit, because
  the answer of the edit reads it. The next edit in the holder compares with it. Without the change, a `delete` after a `move` changed nothing, and a program
  that ran refused a change of a struct that an edit took back.
- **Why a count of collects:** `collect` changes the lines and the records of the programs that stay, so a holder must not answer from its program after a
  collect. A request found `the store has no text 0`. The store counts each collect in the list `LIST_COLLECTS`, and a copy takes the program of its holder
  only with the same count.
- **Why the numbers of new texts:** a new request gives an answer the number of its text in the store, and reads the records that start with this answer.
  A holder kept the number above `NEW_ANSWER` from the time when it computed the answer, so it made an answer again that a record had. A copy reads the
  texts that the store got since the holder read its program. For the same reason a question reads its records again when it read them for an earlier
  request: another branch can have stored one. And an answer that an earlier read left in memory gets no second record when another branch stored it since then.
- **Why a holder keeps no connection to the store:** a copy of a process in a transaction of SQLite has the counts of its locks in memory, but not the
  locks of the system, so a new connection in the copy can read without a lock. And each connection that a copy left open stayed in each next holder.
- **Why `run` in a copy of the server:** a run lasts long, and a copy of a holder would keep the memory of the program of the holder for that time.
- **Why a refused request throws:** a holder must go on after a refused read, so `end_request` throws a `RequestRefusal` with the answer, from any depth of
  the calls.
- **The ends:** a holder ends after 10 minutes without a request, and the holder that waited longest ends when a new one would be one more than N. The
  variables `GIULIA_HOLDERS` (N, 8 if not set, 0 for no holders) and `GIULIA_HOLDER_PAUSE` (600 s if not set) change them.
- **Memory:** a holder of 10,000 functions has 57 MB when no request ran in it yet, 158 MB after the edit that made its program, and about 60 MB after a search for free memory. A
  copy for an edit shares it. A holder searches when no request came for 100 ms and no copy of it runs, because a search moves no value out of a shared page
  ([decision 97](#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)). The next holder of an edit searches before its first
  request when it has 128 MB more than after the last search, because an agent that makes one edit after the other leaves no pause. It
  waits up to 1 s for the end of the holder before it and of the process of the edit. With a wait of 10 ms, a busy machine often left no search, and the
  memory grew by 21 MB with each edit of 100 functions, up to 468 MB after 20 edits. Before a search the
  holder drops the texts of the answers that no question names: 210 edits, half of them by code, left 562 MB without this, and 65 MB with it.
- **Rejected:** the server as the holder. Each copy for a request would copy the table of pages of all programs: 1.6 ms for 170 MB, and 40 to 59 ms for 1,320 MB,
  which is 8 programs of 10,000 functions. And the runtime starts the memory of the server again at each event (`start_run` in `runtime/Machine.c`), so a
  holder waits inside one call. **Rejected:** each read in a copy of the holder, an edit in the holder itself, a holder for each program, and a holder that reads
  the changes of each edit from the store.
- **Why an edit searches before the copy for its tests:** the next holder is a copy of the request, and what only the copy for the tests computes is lost. The code that selects
  a method for a call, and the block of the methods of a name, are answers that only the tests ask for. In a program with 10,000 functions, where one function has 400
  methods, each edit computed them again and took 414 ms. With the search in the request, it takes 34 ms. Both are the median on a quiet machine. With 10 methods, both ways take 13 ms.
  The next edit writes these answers into the store, as it does with the answers of a read. The garbage of the search stays in the next holder until it searches for free memory:
  with 1,000 tests, each edit leaves 2.6 MB in place of 0.4 MB. So this search reads only the start of the tree of each test. In a series of edits without a pause, the program with
  400 methods meets the search for free memory at each 31st edit, which then takes about 215 ms. With a pause of 0.6 s, none does. **The owner** decided on 2026-12-24, after a probe,
  that the request searches. The search has a `catch`, because the branch has the edit already, and a fault must not take the answer of the edit. The memory then counts as one
  from before a `collect`, so no later request uses it.
  For the same reason the request asks which own methods for properties the types have that the run can make: the process of the tests writes the names of their fields for the run. In a JSON
  editor whose tests reach 21,000 functions, each edit computed 148 such answers again, 0.15 s of its 0.5 to 0.6 s.
- **A new branch gets a copy of the holder of its source.** The owner approved it on 2026-12-26. The server gives `branch` to the holder of the source, and the copy that made the
  branch makes its first holder, as the copy of an edit makes the next one. An agent makes a branch for its work, so its first edits are the ones that wait for a new holder. That holder reads the
  whole program, and does not have the answers for the plan of the tests, which only the memory of the source has. In a JSON editor whose tests reach 21,000 functions, the first edit of a new
  branch took 1.9 to 2.4 s, and the second one 2.8 to 3.5 s. With the copy they take 0.9 to 1.1 s and 0.4 to 0.6 s. `branch` takes 0.01 to 0.07 s in place of 0.04 s and less, and a holder
  without a request has less than 1 MB of its own. It counts in the largest number of holders, but it ends before each holder that had a request, so new branches
  take no holder away from a branch with work.
- **Why a `test` request makes the next holder:** in the store with all tests of the platform packages, 91 % of a repeated `giulia test` was the plan of the tests: the
  request looked up the code of each name that the test reaches, and the memory with the answers went away with the request. Now the copy for `test` makes a copy of itself as the
  next holder after the plan and before the tests run. **The owner** approved this way and the limit of 2 GB for each holder on 2026-12-29. In this store, the holder grows from
  738 MB to 1,254 MB for one test and to 1,678 MB for all 1,448 tests, and a second plan needs 0.4 s and 1.5 s in place of 9 s and 18 s.
- **Why the search for free memory comes before this copy:** about 60 % of the new memory of a plan is garbage, a search frees nothing in the pages that two processes share, and in the
  next holder each read of the branch would wait for the search.
- **Why the first of two `test` requests wins:** the server takes a holder with the same program only in the place of the holder that made the request. Without this rule,
  a request with a long plan would throw away the answers that all shorter requests beside it added. The answers of the second request are lost, which costs time only.
- **Rejected for `test`:** the plan in the holder itself, because each read of the branch then waits for it, and a message with the new answers to the holder, because the
  time to take them in is most of the time of the plan.
- **What a holder does not change:** the report of a failed test spends its time in the traced runs, and `save` spends 25 % of its time in the SHA-256 of the language.
- **Shown by:** [HolderTest.jl](../../test/HolderTest.jl): each command gives the answer that it gives without holders, an edit makes the next holder, two
  edits at the same time both hold, a request reads the program that a `load` gave, and the two ends. A read after a refused read and after a fault, an
  agent that does not take its answer or leaves, and the memory after many edits and after 1,000 reads. A new branch gets a copy of the holder of its source, also before a
  `collect` and after a branch with the same name. The next holder has what the tests of the edit need and what the names of their run need, and a fault in the
  search for them loses no edit. The same holds for a `test` request, with the limit of the memory, a test that waits, an agent that leaves, and two requests at the same time. The kinds `servers` and `store` of
  [run-comparisons.jl](../../test/run-comparisons.jl) find no difference with N = 2 and a pause of 1 s. The probes
  [holder-server.patch](../../probe/holder-server.patch), [holder-times.jl](../../probe/holder-times.jl), [holder-pass.c](../../probe/holder-pass.c) and
  [holder-profile.jl](../../probe/holder-profile.jl) gave the numbers of steps 1 and 2, and [holder-memory.jl](../../probe/holder-memory.jl) the memory.

## 95. `GC.gc()` starts a search, and a search gives free pages back to the system

**Built in [compiler/](../../compiler/) and [Machine.c](../../runtime/Machine.c). `GC.gc()`: the owner agreed on 2026-12-18 to it as the first point
of part 4 of [the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#16-the-design-of-step-2). The form of Julia: the rule
[GR-JULIA-PROGRAMS](../requirement/accepted-requirements.md#gr-julia-programs), which the owner gave on the same day. The pages for the next search:
[section 5 of the plan](../../plan/pending/the-program-gets-its-memory-back.md#5-the-search-for-free-memory), which the owner approved. The other points:
proposals.** `GC.gc()` and `GC.gc(full)` start a search in a run with pages. After each search, the machine gives back to the system each free page that
the run wrote, beyond as many as the run can take until the next search. [Decision 162](#162-the-next-search-starts-after-32-times-the-bytes-that-live-from-64-mb-to-256-mb) says how many
bytes these are. Each search first clears 16 KB of the stack below its frame.

- **Why `GC.gc()`:** a holder waits inside one call, so its run does not end. It needs a search between two reads, when it holds the least data.
- **Why the give-back during the run:** the end of a run gives pages back, and a holder does not reach it. Without the give-back, a program that held
  160 MB one time keeps 160 MB.
- **Why the form of Julia:** a Julia program calls `GC.gc()`, and it must run in Giulia. Giulia has no modules, so the parser reads `GC.gc(...)` as one
  name that the compiler knows. Each other name of the module, such as `GC.enable`, stays rejected. `full` changes nothing, because Giulia has one kind
  of search. A use of the value of the call is rejected, as for `push!`, while Julia gives `nothing`.
- **Why the pages for the bytes until the next search:** a run with more live data than 256 MB takes as many bytes as are alive before its next
  search. With pages for only 256 MB, such a run gave pages back at each search and took them again from the system. `SeedTest`, whose clone starts a server,
  then went over its limit of 60 s two times in a run of all files. With this rule it took 53.2 s, and 58.2 s on `main`.
- **Why the clear of the stack:** the frames of a search lie where a function that returned had its frames. A word that the search does not write keeps
  its old value, and an old address there keeps a dead value alive.
- **Why `GC.gc()` does nothing in a region:** in a traced run and in the compiler in the process of Julia, nothing becomes free during a run.
- **Cost:** one name of the language and one field of the machine. The numbers of the names after `GC.gc` change by 1, and a store keeps its slots
  by their text, so no store changes. A clear of 16 KB before each search. A page that a run takes again after a give-back costs a fault of the
  system in place of a clear.
- **Shown by:** the test "a search on request" of [LanguageTest.jl](../../test/LanguageTest.jl). A function that uses its values after three searches
  gives the result of stock Julia, and a run of 256 MB that drops 160 MB of arrays gives 95 MB back, as `/proc/self/statm` shows.
  `run_large_arrays` of [LanguageProgram.gl](../../test/LanguageProgram.gl) calls `GC.gc(false)`, so the printer and the comparisons read it too.

## 96. A value whose address C saw does not move

**Built in [CFunction.gl](../../compiler/CFunction.gl), [Machine.c](../../runtime/Machine.c) and [TracedRun.c](../../runtime/TracedRun.c). The rule:
the owner agreed on 2026-12-18, with [GR-JULIA-PROGRAMS](../requirement/accepted-requirements.md#gr-julia-programs). The bit in the header and the free of the
bit: proposals in [part 4 of the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#16-the-design-of-step-2), which the owner
agreed to with the rule. The helper of the machine: a proposal.** When a `ccall` gives C the address of a text or of the elements of an array, the
value does not move any more. It still becomes free when nothing holds it. `free_address!` ends this, so the value can move again.

- **Why:** Julia never moves a value, so a Julia program has no `fix_address!`. Without this rule, a search moves the elements that C keeps, and the
  program gives another result with no error.
- **Why a bit in the header, and not the list of `fix_address!`:** a program can give C the same buffer at each call. The list needs a search for
  each call, and the bit one write. The highest bit of the 4 bytes after the number of the type is free. The plan gives `objectid` the other 31 bits.
- **Why the bit is on the array, and not on its block:** the 8 bytes before a block hold a negative number, so all their high bits are set. A Julia
  program must hold the array while C uses its elements. So the search finds the bit on the array, and keeps the page of its block too, as for a
  fixed array.
- **Why a helper of the machine, and not a write in the code:** a constant text lies in the block of the code, which can not change. The machine writes
  the bit only into the memory of the run: the pages, the region, or the two regions of a traced run. A constant never moves. `free_address!` writes
  only a bit that is set, so it never writes into a constant.
- **Why the bit in a region too, where nothing moves:** `free_address!` of a value that C saw must give the same outcome in a traced run as in a run
  with pages.
- **Cost:** one field of the machine, and a call of it for each text or array at each `ccall`. A page with a value that C saw does not move while the
  value lives, so more pages can stay part empty. Each text of a program that the server gave to SQLite kept its page of 64 KB, and a holder grew to
  1,055 MB after 100 edits of 100 definitions. SQLite copies the text during the call, so `bind_text!` of [Database.gl](../../server/Database.gl) ends the
  mark after it. The holder then has 129 MB.
- **Shown by:** the test "C functions" of [LanguageTest.jl](../../test/LanguageTest.jl). `keep_address_as_in_julia` gives C the address of 1,000 bytes
  without `fix_address!`, and the elements lie in another page than the array. Each search moves each page that can move. Without this rule, Giulia
  gave the sum 0 and stock Julia 99500. Now both give 99500. `free_after_c` gives C a constant text and an array, frees the array, and its second free
  ends the run.

## 97. A search moves no value out of a page that a copy of the process shares

**Built in [Machine.c](../../runtime/Machine.c). That the search asks the kernel about each page: the owner chose this on 2026-12-18, after the
[probe](../../probe/shared-pages.c), in place of a rule for all pages until the copy ends. That the page of zeros of the kernel does not count: the
owner agreed on 2026-12-19, after part 5 of the plan found it. The other points: proposals in
[part 4 of the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#16-the-design-of-step-2).** When a process makes a copy of
itself, both share each page until one of them writes it, gives it back, or ends. Before it marks, the search reads `/proc/self/pagemap`, which has
8 bytes for each page of 4 KB: bit 63 says that the page is in memory, and bit 56 that only this process maps it. A page of 64 KB is shared when one of
its 16 pages is, and that page is not the page of zeros of the kernel. The search moves no value out of a shared page, and no value that a pointer in
4 KB that are still shared points to.

- **Why:** a move writes into the old page, and the kernel then makes a second copy of it. A holder makes a copy of itself for each edit.
- **Why the kernel, and not the moment of the copy:** the machine does not learn that a copy was made, because the holder makes it with `clone3`
  through a `ccall`. A rule for all pages until the copy ends would stop the moves of all older pages for the whole life of a copy, such as the next
  holder. With the kernel, the rule ends for each page when it stops being shared, also in the parent.
- **Why the values that a pointer in shared memory names:** the correction of a pointer to a moved value would write there, and the kernel would copy
  these 4 KB.
- **Why 4 KB for a pointer, and not the page of 64 KB:** the kernel copies 4 KB at a write. A process that wrote a new pointer has these 4 KB alone, so
  its correction takes no memory. While each page with one shared part held all values that it names, each new value that an old object named kept
  its page of 64 KB. A second `set` of a program with 36,356 definitions in one store stopped then at the limit of 4 GB with 1,169 MB of live values:
  2,464 MB of pages with 72 MB of live values stayed only for this reason. Memory that is still shared has only values from before the copy, so it
  can not name a new value.
- **Why not the page of zeros:** the kernel maps one page of zeros into each process where it read memory that it never wrote, and
  `/proc/self/pagemap` gives it as shared. The search reads such memory itself, because it follows each place of the room of a block of elements, also
  the places behind the last element. So the page of a block of a growing array counted as shared at the next search, and no value that the block
  points to moved. A write there gives the process a new page in each case. The ioctl `PAGEMAP_SCAN` names the page of zeros (`PAGE_IS_PFNZERO`), and
  the search asks it only for the 2 MB that hold a page that `/proc/self/pagemap` gives as shared. A kernel before Linux 6.7 does not know the ioctl,
  and a build with older headers does not use it; then the page of zeros counts as shared, as before.
- **Why the flag for the open:** the copy of a test or of a call is not dumpable, so that the system writes no report of its crash, and then only root
  can open its pagemap. So the copy is dumpable only for the open. Without the file, each page counts as only here, and the search moves as before.
- **Rejected:** that each search compares the process id with that of the last one, because only the copy learns of the copy, and nothing learns of
  its end. A function of the language that makes the copy, because it is a new name, and a copy made through a `ccall` still gets moves.
- **Cost:** one read of 8 bytes for each 4 KB page in use at each search: 2.9 to 3.4 ms for 256 MB in the probe. In a huge page of 2 MB, the parent
  can read "only here" for a page that the copy still maps. A move then copies a page that is still shared, which costs memory and never gives a wrong
  result.
- **Shown by:** the test "a search on request" of [LanguageTest.jl](../../test/LanguageTest.jl). A function keeps 100,000 boxes, makes a copy of its
  process with `fork`, and calls `GC.gc()` while the copy waits. Each search of the tests moves each page that can move. Its own memory
  (`Private_Dirty` of `/proc/self/smaps_rollup`) grew by 4,860 kB before this rule, and by 944 kB with it, of which 800 kB is the list of the work of the
  search. In the same test, a function keeps each 100th of 4 million boxes in an array: its run grew by 29 MB while the page of zeros counted as
  shared, and by 2 MB without it.

## 98. `objectid` gives a value its number as Julia does: from its contents, or from the run at the first ask

**Built in [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [LlvmHelper.gl](../../compiler/LlvmHelper.gl) and [Machine.c](../../runtime/Machine.c).
That a value gets its number at the first ask, in the 4 bytes before it: section 5 of the
[plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#5-the-search-for-free-memory), which the owner approved. The other points:
proposals in part 4 of the same plan.** `objectid(x)` gives a `UInt64`, as in Julia. The compiler knows the type of `x`, so it writes the code for
this type:

| Type | The number |
| --- | --- |
| text | a hash of its bytes, so two texts with the same bytes have the same number. A step mixes 16 bytes with one product of 128 bits, as `wyhash` does |
| array, struct that can change | the next number of the run at the first ask, in the 31 low bits of the 4 bytes after the number of the type |
| number, `Bool`, address of C | a mix of its bits and its type with the last step of SplitMix64, so `1` and `UInt64(1)` differ |
| struct that can not change | its type number ([decision 114](#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)), mixed with the number of each field, so two such structs with the same fields have the same number |
| type | its type number, which is the same in each process of a store |

- **Why:** Julia promises the same. A value that can change has a number of its own, and each other value gets its number from its contents. Julia
  takes the number of a value that can change from its address, but in Giulia a search can move the value.
- **Why at the first ask:** most values never get a number, and a value keeps its number when it moves, because a move copies the 8 bytes before it.
- **Why a counter in the machine:** each run of a traced run has a machine of its own, so both runs give the same numbers to the same values. After
  2^31 - 1 numbers the counter starts again at 1. This does no harm, because an `IdDict` compares the values too.
- **Why the hash of a text in LLVM:** the helper only reads, so a constant text in the block of the code, which can not change, gets a number too.
- **Why 16 bytes in one step:** with one product for each byte, the hash took half of the time of a look up in a dictionary with short texts
  ([measure 8](../../plan/pending/the-program-gets-its-memory-back.md#12-the-proof-and-the-measures)).
- **Where it differs from stock Julia:** the numbers themselves, which
  [section 4 of the plan](../../plan/pending/the-program-gets-its-memory-back.md#4-what-the-language-gets) allows.
- **Shown by:** the function `run_object_ids` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which stock Julia runs too. It asks 17
  questions, such as whether two arrays with the same elements differ, and both give "yes" to each. With the settings of the tests, its array and
  its struct moved 1,398 times each in one run. The function keeps them from deep in the stack, because an old word of the stack keeps the page of a
  value at its place.

## 99. An executable carries only the code of a run

**Built in [compile.sh](../../runtime/compile.sh), [ExecutableMain.c](../../runtime/ExecutableMain.c) and [Build.gl](../../server/Build.gl)** by step 1 of
[an executable carries only the code of a run](../../plan/done/an-executable-carries-only-the-code-of-a-run.md). **That `giulia` carries the small
run process: the owner, 2026-12-19. The script and the files: a proposal.** `runtime/compile.sh` links two run processes from one set of object files.
The small one has the `main` of `ExecutableMain.c`, and the linker keeps only the code that `run_executable` reaches. `ExecutableBytes.S` puts its bytes
into `giulia`, and `giulia build` copies them to the start of each executable.

- **Why:** a new feature of the server does not make each executable larger. The instances made each executable 26 kB larger, and an executable never
  starts an instance.
- **Why inside `giulia`:** nothing beside `giulia` can go missing, and the places that copy or start `giulia` stay as they are.
- **Rejected:** a second file beside `giulia`, which each place that copies `giulia` must copy too. **Rejected:** a `Makefile`, because a person then
  needs `make` too. **Rejected:** a compile of the small run process at the build, because then a build needs a C compiler
  ([decision 68](#68-an-executable-is-the-run-process-with-a-program-behind-its-end)).
- **Cost:** `giulia` carries the small run process: 114,472 more bytes on 2026-12-22. The small run process exports no names, so a program that calls a function of the run process by name
  stops in an executable with the fault of a missing C function. The old line `cc ... runtime/*.c` does not link any more, because two files have a
  `main`.
- **Shown by:** [BuildTest.jl](../../test/BuildTest.jl): an executable starts with the bytes that `giulia` carries, has the names of a run and no name of
  the server, and needs the C library 2.35 at most. Its run process alone says `this file has no program`. Step 2 of the plan: `give_zero` has
  49,243 bytes, against 114,779 bytes before, and the proof of the executables gives no difference.

## 100. A value of an open type is an address, and a number gets a box

**Built** in part 2 of step 2 of [the plan of the calls that select their method](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **A proposal** of the assistant in "The design of part 2" of the plan. `Any`, an abstract type and a union are
*open* types: their values can have more than one type. A value in a place of an open type is an address with the number of its type in the 8 bytes before it.

- **A text, an array and a struct that can change** are such an address already.
- **A number, a `Bool`, an address of C, a type and a struct that can not change** get a box: a new value in a page with the number of its type and the value. Its description is
  that of its type.
- **A number, a `Bool` or a character of the text** needs no new value: its box is a constant in the code of the function too. So `items[1] = 2` takes no memory for a `Vector{Any}`.
  A number of the text that changes its type in the place, as in `Union{Float64,Nothing}[1]`, gets a new box.
- **`nothing`** is a constant in the code of each function that uses it, outside the pages. `x === nothing` tests the type, so two copies give the same answer.
- **A value of `DataType`** is the address of the description of its type. So `typeof(x)` reads the number of the type before the value, and takes the entry of its slot.
- **Why:** one form for each value in an open place. `isa` reads 8 bytes before the address, and the search finds each box as a value of its own. Julia does the same.
- **Rejected:** a place with room for a type number and the largest value. An abstract type has no largest value, and a new subtype would change the layout of each
  struct with such a field.
- **Rejected:** `nothing` as a value in a page. The constant needs no slot and no search.
- **Cost:** 16 bytes and a call of the run process for each number in an open place. A read of an open value needs a test with `isa` before its use.
- **Shown by:** `run_open_values`, `run_open_arrays` and `run_boxes` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which give the result of stock Julia. The tests search after
  each 100 values, move the values and check the memory after each call, and `run_boxes` keeps 200 boxes through each search.

## 101. A call with exact types gets its method from the compiler

**Built** in part 2 of step 2 of the same plan. **The owner** approved the rule with step 1 of the plan; the question is **a proposal** of the assistant. A method fits a call
when each type of the call is a subtype of the type of the method at its place. Of the methods that fit, the one wins that accepts the fewest types: each call that fits
it also fits each other one.

- **The question `ASK_SELECTION`** has the slot of a call as its name, such as `width(Label)`. Its answer is the methods that fit best: one that wins, none, or two and more
  without a winner. The method with exactly the types of the call wins without the question.
- **The caller** converts each argument to the type of the method, so a value gets a box where the method has an open type. The code calls the method itself.
- **Two methods without a winner** give an error that names both, also when Julia selects one. An agent adds a method for the call or makes one of them narrower.
- **Why:** an answer changes only when the winner changes. So a new method of `width` makes the compiler check again only the callers of the slots where it wins.
- **Rejected:** each caller reads all methods of the function and selects itself. A new method then checks each caller again.
- **Rejected:** an error when no method has the exact types of a call. A Julia program with abstract types then fails.
- **Cost:** one more question for each slot of a call without its exact method. A new method computes the selection of each such slot of its function again.
- **Shown by:** the tests "The method that accepts the fewest types" and "a new method changes only the calls where it wins" of
  [CheckerTest.gl](../../test/CheckerTest.gl), and `run_selection` of [LanguageProgram.gl](../../test/LanguageProgram.gl).

## 102. The checker knows the type of a variable behind a test

**Built** in part 2 of step 2 of the same plan. **A proposal** of the assistant in "The design of part 2" of the plan.

- **The type of a variable** is the type of all its values: the wider of two types, or a union with `Nothing`. Two other types are an error, as before.
- **The type of now** comes from the last assignment and from the tests: in the branch where `x isa T` holds, `x` has the type `T`, or its own type when that is narrower. In the
  other branch, a union loses its members of the type `T`. `x === nothing` is `x isa Nothing`, and so is `===` with each other value that is the only one of its type: `missing`,
  a struct without fields that can not change, and a function with a name. A local function, and a value that holds one, tells no type: its variables come
  from the check of the method around it, and that check can wait for this one. `!`, `&&`, `||` and a guard such as `x isa Label || return 0` combine the tests. After an `if`, the branches that reach its end join. A loop gives each variable that it assigns its whole type.
  A `catch`, a `finally` and the code after a `try` can start after each statement of the blocks before them, so they do the same.
  When the function has a variable with the name of a `catch`, as `failure` in `catch failure`, the `catch` assigns this variable.
- **A test that narrows nothing:** a type that does not exist, and a type of which no value can exist, such as a struct with an error, narrow nothing. The check of
  `isa` gives the error or the obstacle of the type, so no check reads the fields of such a type. Found by the random programs of part 6.2 of plan B.
- **A branch whose test can never hold: the owner, 2026-12-22.** The types of the values can say that a test never holds, such as `x isa Label` for
  `x::Int`, or that it always holds. The checker does not check the branch that never runs, its results add nothing to the result type, and the
  function has no code for it. The test itself still runs, because it can have effects. The same holds for the right value of `&&` and `||`, for the
  body of a `while`, for each block of a `try`, and for what follows an `if` or a `try` when no branch that runs reaches its end. A `throw` ends a path as
  `error` does. Only a test of a type decides, so a written `false` has a
  checked branch. When each result of a method is in such code, the method gives no value, as a method that ends with `error`.
- **The check runs again** while the whole type of a variable grew after a read. Each check starts with the types that the last one found, and a type
  only grows, so this ends. After the last check, `cut_block!` takes the code that never runs out of the tree, so no later step sees it.
- **Why:** a Julia program tests a value with `isa` or `=== nothing`, and then uses it without a cast. Julia finds the same types.
- **Rejected:** the type of a variable from its first value only. `best = nothing` and then `best = label` is a common form in Julia.
- **Rejected:** an error for a test that can never hold, because a Julia program with such a test must run. **Rejected:** to check the branch with the
  type of the test, because the code would then read an `Int` as a `Label`.
- **Cost:** the check of a function with a loop runs again for each variable that gets its type from another one that grew later. In code that never
  runs, a call is no use for `callers`, and a field without its number stays a name that a rename does not change.
- **Shown by:** the tests "A value of an open type", "A branch whose test can never hold has no check and no result" and
  "Types and structs" of [CheckerTest.gl](../../test/CheckerTest.gl), "a use in code that never runs" of
  [BinderTest.jl](../../test/BinderTest.jl), "a variable whose name a `catch` has holds the exception behind each block around the `try`" of
  [BlockValueTest.jl](../../test/BlockValueTest.jl), "`===` with the only value of a type tells the type" of [MissingTest.jl](../../test/MissingTest.jl), and `run_nothing`, `run_decided_tests` and `run_without_dead_code` of [LanguageProgram.gl](../../test/LanguageProgram.gl).

## 103. The conditions of a method are two parts of its thing

**Built in [Condition.gl](../../compiler/Condition.gl), [Merge.gl](../../compiler/Merge.gl) and [StoreWrite.gl](../../server/StoreWrite.gl)** by step 2 of
[a method says what it requires and provides](../../plan/done/a-method-says-what-it-requires-and-provides.md). **That a condition is data of the store,
and that a method has it: the owner, 2026-12-19. The form of the parts and the rules of the merge: a proposal.** A method has the parts `requires` and
`provides` beside its content. A part holds its conditions as the printer writes them at the start of the body, with their comments, and it names an
argument by its place, as `var"#2"`. The binder takes the conditions out of the tree of a definition, and `read_content` joins the three parts into one
text again.

```julia
function get_share(part::Int, whole::Int)          # an agent sends and reads one definition
    requires(0 <= part && part <= whole)            # the part `requires`: requires(0 <= var"#1" && var"#1" <= var"#2")
    provides(share -> 0 <= share && share <= 100)   # the part `provides`
    return div(part * 100, whole)                   # the content has no condition
end
```

- **Why:** a new name of an argument changes only the content, and a new name of a thing changes only the name of this thing. A new condition gives only
  its part a new version, so a merge takes a new body and a new condition together. The checker, the uses and the notes see one definition, so they
  need no code of their own for a condition.
- **Why a text, and not a tree:** a part is stored, compared and merged as a content is.
- **The merge** works on each part alone. Three rules make a condition a part of the definition, as the body is:
  1. A delete on one side and a new condition on the other side give a conflict of the content, as a delete and a new body do.
  2. A condition where only open names got their things is no edit. The name that counts is the one of the source, also when the target gave the thing another name. Otherwise
     a call that an agent changed from `g` to `u` looks as if the open name `g` got its thing, when the target has the function `u` under the name `g`.
     When the target changed nothing, it gets such a condition of the source, as it gets such a body. When both sides gave an open name a thing, and the two things
     are not the same, the condition conflicts, as a body does.
  3. When the merged parts do not make a definition that the reader accepts, the definitions conflict, and the merged program keeps the definition of
     the target. This occurs when the name of the result of a `provides` of one side is a name in the body of the other side. A conflict shows the
     merged parts with the source version of each part in conflict, or the whole definition of the source for a conflict of the content.
- **Rejected:** one part for both kinds of condition, because then a new `requires` and a new `provides` from two branches conflict. **Rejected:** that
  the conditions go with a content of other types, because `bind` changes the types of a method, and then the new condition of the other side is lost.
  **Rejected:** a definition of its own for each condition, which repeats the arguments.
- **Cost:** the store has the form 104, so an older server refuses it, and the seed is made again. The table `contents` of the server in the language has a
  row for each content with each set of conditions, and `collect` counts the contents, not the rows. A read of a method with conditions joins three texts
  first.
- **Shown by:** "the parts of a method with conditions" in [BinderTest.jl](../../test/BinderTest.jl), "the conditions of a method are parts of their own"
  in [MergeTest.jl](../../test/MergeTest.jl), the conditions in [ReaderTest.jl](../../test/ReaderTest.jl) and [CheckerTest.gl](../../test/CheckerTest.gl),
  and the random comparisons, whose random texts have conditions.

## 104. A broken condition is data until something shows it

**Built in [LlvmText.gl](../../compiler/LlvmText.gl), [Machine.c](../../runtime/Machine.c), [Condition.gl](../../compiler/Condition.gl) and both
servers** by step 3 of [a method says what it requires and provides](../../plan/done/a-method-says-what-it-requires-and-provides.md). **That a fault
is data, and that whoever shows it puts in the names: the owner, 2026-12-19. The form of the data: a proposal.** The code of a method checks each
`requires` at its start and each `provides` before each `return`. A broken condition is the fault `FAULT_REQUIRES` or `FAULT_PROVIDES`. It ends the run when no `try` waits, and else
a `catch` takes it as a `ConditionError` ([decision 50](#50-a-fault-is-an-exception)).
The machine keeps each fault as data: its kind, two numbers and a text. For a condition, the first number is the slot of the method and the place of
the condition in its part, and the text is the value of the method, which the run prints before its memory goes. Each run process that a server reads
sends this data in its answer, and the server writes the reason with the names of now.

```text
get_share(500, 100)       the code knows: FAULT_REQUIRES, slot 17, place 1
the server writes:        the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`
after a rename:           the caller broke `0 <= part && part <= whole` of `compute_share(Int, Int)`, and nothing compiled again
```

- **Why:** the store keeps data with long numbers and puts in the names only when it shows something, as `explain` does with its calls. So a new name
  compiles nothing, and a running instance gives the new name at its next broken condition. The `ConditionError` holds this data too. It has no text for the program until
  the language has `showerror`, which makes the text when the program shows it, as `showerror` of Julia makes the text of a `BoundsError`.
- **The value of a `provides`:** the code passes the address of the result as a value of an open type, with the number of its type in the 8 bytes before
  it. For a condition that does not name the result, it is the address of `nothing`. The print reads the description and the name of the type through the program table
  ([decision 114](#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)). So the code holds no name, and a new
  name of a struct or of a field compiles nothing.
- **Rejected:** a table of the texts of the conditions in each run, which the server writes with the names of the start of the run. Its names go stale
  when the program changes under a running instance, and the server must write it for each version of a program, also when no condition breaks.
  **Rejected:** the text of a condition in the code, because a new name of an argument then compiles the method again.
- **Cost:** the answers of the test run, the function run, the traced run and the instance have three more numbers. An executable has a table of the
  texts of its conditions from its build ([decision 113](#113-a-request-runs-at-its-safety-level)). `giulia run` and a server of its own have no server
  that shows the fault, so they write the slot and the place of the condition.
- **Shown by:** "a broken condition ends the run, as in stock Julia" in [LanguageTest.jl](../../test/LanguageTest.jl), with and without copies, and
  "a broken condition, with the names of now" in [ExplanationTest.jl](../../test/ExplanationTest.jl).

## 105. A condition only reads, and the summary of a method says what the method can change

**Built in [Summary.gl](../../compiler/Summary.gl), [Question.gl](../../compiler/Question.gl) and [Checker.gl](../../compiler/Checker.gl)** by step 4 of
[a method says what it requires and provides](../../plan/done/a-method-says-what-it-requires-and-provides.md). **That a condition only reads, by
rule 2 with a summary of each method: the owner, 2026-12-19. The steps, the objects and the four parts of a summary: a proposal.** A condition can
change no value that existed before it, can not change the memory of the run, and can have no effect outside of the program. Two questions find
what a method can change:

- `ASK_LOCAL_FACTS` gives the steps of the body of one method over its values, without the methods that it calls: which values a value can be, what a
  value holds, which values change, which calls there are, what the method gives back, and its effects.
- `ASK_SUMMARY` says which objects of the arguments the method can change, which ones its result can be, which ones a new result can hold, and
  whether it has an effect outside of the program. It solves the local facts of the method with the summary of each method that the method
  calls, and the methods of a cycle of calls together
  ([decision 118](#118-the-cycles-of-calls-are-data-and-a-summary-reads-the-summaries-of-the-methods-that-its-method-calls)).

```julia
function first_part(lists::Vector{Vector{Int}})     # summary: the result can be the parts of argument 1
    return lists[1]
end
function f(lists::Vector{Vector{Int}})
    requires(add_zero!(first_part(lists)))          # error: this call can change lists, and a `requires` keeps `!writes`
    requires(add_zero!(copy(lists[1])))             # no error: the change is in a new array
    return 1
end
```

- **Why an argument and its parts are two objects:** a method that adds an element to a new array that holds an argument changes the array, not the
  argument. With one object for an argument and its parts, such a call changed each object that the argument reaches.
- **The new values of each step are one object.** Each array, struct and `copy` that the body makes has an object of its own, and so have the new values
  that a call gives or leaves in its arguments. So a write of one new array is no write of another one. The array of each pass of a loop is
  made by the same step, so these arrays are one object.
- **Two arguments can be one object,** because a caller can give one value two times, or a value and a part of it. So what a method puts into one
  argument, a read of each other argument can give. An argument that can hold no other object, such as an array of numbers, gets nothing.
- **A text is an object** that a result or a new value can hold, because it needs memory. No write changes a text, so it is never one of the changed
  objects. A written text is a part of the program, and no object.
- **The reach of an edit:** a new body gives its method new local facts. Each summary that read them solves again, and each condition whose summary
  changed gets its check again. A summary with the same answer stops the way, so a new body that writes nothing more reaches no condition.
- **Rejected:** rule 1 of the plan, which refuses each write, also of a value that the function made.
- **Cost:** only the check of a method with a condition asks a summary. An object is one bit of a number. A summary knows 30 arguments, and the object of
  the 30th argument is also the object of each argument after it. The 31st place belongs to the scoped values. The last bit is the object of each step that
  has no other one. This is less exact, and never wrong. Of the 1,425 methods of the compiler, four need more bits than the 63.
- **Shown by:** "Conditions" in [CheckerTest.gl](../../test/CheckerTest.gl), with each form of a write and of an effect, and "An edit
  that lets a function write" in [QuestionTest.gl](../../test/QuestionTest.gl).

## 106. A call with values of open types selects its method when the program runs

**Built** in part 3 of step 2 of [the plan of the calls that select their method](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **The owner** approved the rule with step 1 of the plan.
The four slots, the table and the order in the block are **a proposal** of the assistant in "The design of part 3" of the plan. `width(item)` with
`item::Item` calls the slot `select width(Item)`. Three more slots without a definition stand behind it: the block `methods width(Item)`, and the
entries `open width(M)` and `boxed width(M)` of each method `width(M)` that can fit.

- **The checker** finds the methods that can fit: at each place, a type can be below both the type of the call and the type of the method. No such
  method is an error, as for a call with exact types. The result type of the call is the join of the result types of these methods, and two exact
  types give `Any`. Two tuples of one size join part by part ([decision 205](#205-a-loop-over-a-value-of-the-program-calls-iterate-and-each-other-loop-stays-as-it-is)). When one of them gives no value, the call gives none
  ([decision 131](#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none)).
- **The code of `select`** gives the run process the type at each place of the call: the type in each open value, and the type of the call at each
  other place. The run process gives the entry of the method that wins, and the code calls it with each argument as one pointer.
- **The run process** keeps a table of selections outside the pages of the values. The key of a row is the address of the block and the addresses of
  the descriptions of the types, and its value is the slot of the entry. On a miss, `select_method` reads the block: a method fits when it accepts the type at each place, the type
  itself or a type above it. The compiler writes into the block which method accepts fewer types than which other one, so the rule is that of
  `ASK_SELECTION`, and the run process compares no two methods.
- **No method, or two without a winner,** stop the run with "no method fits the call f(Shape) with the types of its values" or "the call
  f(Shape, Shape) fits f(Shape, Box) and f(Box, Shape) with the types of its values, and none of them accepts fewer types". Julia gives a
  `MethodError` in both cases.
- **Where only Julia can have a winner,** the run ends as at each other limit of the language, and no `catch` takes this end, as the last part of this decision says.
- **An error in a method that can fit** blocks each function that calls `select f(T)`, as an error blocks each caller of a call with exact types.
  The server in Julia follows the checks of the four slots. The server in the language finds the methods that can fit the call, because no
  question of the slots leads back to the function. The four slots are no test, and `blocked_count` does not count them. Found by the random
  programs of part 6.2 of the plan.
- **Why:** a new method changes only the block of `methods`, and no caller, while the result type of the call stays. An edit puts a new block at a
  new address, so a row of an old block is not used again. A new code file can put a block at an old address, so the table is empty after it.
- **Rejected:** the list of the methods in the code of each caller. A new method then compiles each caller again.
- **Rejected:** a run process that compares the types of two methods itself. The rule of a winner then has two forms, in C and in the compiler.
- **Cost:** a call of the run process and a search in its table at each call with values of open types, and a box for each number among the
  arguments.
- **Shown by:** `run_open_calls` and `fail_open_call` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which give the result of stock Julia,
  also for the two faults, the test "a call with a value of an open type selects its method when the program runs" of
  [CheckerTest.gl](../../test/CheckerTest.gl), and the test "a call with an open value that can reach a method with an error blocks its function,
  as in the server in Julia" of [NewServerTest.jl](../../test/NewServerTest.jl).

**Where Julia can have a winner, the run ends.** **A decision of the assistant** of 2026-12-24.

- **The problem:** Julia has an order for some pairs of methods where none accepts fewer types, such as `f(::Union{Int,Nothing})` beside `f(::Integer)`. `f(1)` runs the first one there. A
  `MethodError` in its place goes into a `catch`, and the program runs on with another result than in Julia.
- **The rule:** the run throws the `MethodError` only when it is sure that Julia has no winner either. Each method that fits must lose against another one that fits: this one accepts fewer
  types, or the first one surely does not win against it. Else the run ends with "the language does not know which method Julia takes: …", and no `catch` takes this end.
- **A method surely does not win against another one** when one place decides (`loses_surely` of [TypeMatch.gl](../../compiler/TypeMatch.gl)). A place decides in two cases:
  - The type of the first method is above that of the other one, and none of the two names a type parameter.
  - Both types have one name: none is a union, a type parameter or a `Type{T}`. One of them has nothing in braces. The type of the first method is not below that of the other one.
- **How sure this is:** the rule was never wrong for 2,090,532 random pairs of methods beside `Base.morespecific` of stock Julia. For two methods that have only types without braces and without
  unions, the rule always decides. So a program without unions and without type parameters keeps its `MethodError`.
- **In the block:** a second list of rows behind the rows of the order, with one bit for each other method. The block has them only when a pair without an order can have a winner in Julia. The bit 36
  of the first word says so. A pair without a common call does not count, such as two methods for two different structs: the run reads the bits only for methods that fit one call.
- **`hasmethod` in the run** gives `false` where the call throws the `MethodError`, as in Julia, and ends the run where the call ends it.
- **A call with exact types** needs no such rule. The compiler refuses it, and in an exact code it is a stop that no `catch` takes.
- **Rejected:** the order of Julia for unions in this step. Its rule has special cases for unions, for braces and for type parameters, and each one needs a comparison of its own.
- **Shown by:** the test "a catch takes the end of a call without a winner only when Julia has no winner" of [LanguageTest.jl](../../test/LanguageTest.jl), the test "a method that surely does not win
  against another one does not win in Julia" of [TypeParameterTest.jl](../../test/TypeParameterTest.jl), and the random calls of `compare_run_selections`.

## 107. The record of a test names each method that a call with values of open types selected

**Built** in part 3 of step 2 of the same plan. **A proposal** of the assistant in "The design of part 3" of the plan.

- **A copy of a test** writes each new row of its table of selections into memory that it shares with the process of the tests, as it does with
  its marks. The answer of the run gives the rows after the marked slots.
- **A server names a row** `selected width(Label)`: the name of the function and the types of the call when it ran. The store keeps these names
  with the used slots of the run, and a result in the memory has them in a field of its own.
- **The key of such a name** is the answer of `ASK_SELECTION` for `width(Label)`. A result holds when each used slot and each such name has its key.
- **Why:** a new method then runs again only the tests whose selection it changes. The marks alone do not see a new method, because the code of
  each slot that ran stays the same.
- **Rejected:** the key of the block of `methods` for each test that called through it. A new method then runs again each test that calls the
  function with a value of the open type.
- **Cost:** a server computes `ASK_SELECTION` for each such name of a kept result that it reads. A test can record 1,048,576 numbers, and a test
  that needs more stops.
- **Shown by:** the test "a new method runs again only the tests whose selection it changes" of [ServerTest.jl](../../test/ServerTest.jl) and of
  [NewServerTest.jl](../../test/NewServerTest.jl). Of two tests that call `area` through one function, only the one with a `Box` runs again after
  `area(box::Box)`, and a new server finds both results in the store.

**A selection without a winner is such a row too.** **A decision of the assistant** of 2026-12-24.

- **What it is:** two methods fit the types of the values, and none of them accepts fewer types. The call throws a `MethodError`, and a `catch` can take it. The `hasmethod` gives `false`.
- **Why:** the test can then pass, and a third method gives the call another end. Without the row, the kept result stayed valid after this edit. The key of the row is the answer of
  `ASK_SELECTION`, which names both methods, so an edit that adds or deletes one of them changes it.
- **One row for each list of types,** as for each other selection, so a loop that takes 300,000 such exceptions does not fill the record.
- **Shown by:** the test "the result of a test depends on each selection without a winner whose exception it takes" of [OperationServerTest.jl](../../test/OperationServerTest.jl).

**A tuple has the type that the call knows in such a name.** **A decision of the assistant** of 2026-12-24.

- **What the run knows:** a tuple in the place of an open type has only the type `Tuple` or `NamedTuple` in the row, because no type is made for its parts. The type of the call can say more, as
  `Tuple{Vararg{Int}}` or `Union{Nothing,Tuple{Int,Int}}`.
- **The name has the tuple types of the call,** such as `selected count_parts(Tuple{Vararg{Int}})`. So its key changes when a new `count_parts(parts::Tuple{Vararg{Int}})` wins.
- **When the types of the parts decide,** the name is that of the block of the methods, such as `selected methods count_parts(Any)`. Its key has each method that the parts can select, so the test runs again after each change of this list
  ([decision 323](#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows)).
- **Shown by:** the test "a new method for the type of a tuple runs each test again whose selection it changes" of [ServerTest.jl](../../test/ServerTest.jl) and of [NewServerTest.jl](../../test/NewServerTest.jl).

**A type whose abstract types the run read is such a name too,** as `type Box`. **A proposal** of 2026-12-23.

- **What reads them:** `value isa Shape` for a value of an open type, and the check that a declaration such as `declares(throws(Shape))` names the type of an exception.
  Both find the abstract types above the type of the value in its description, and write the mark of the slot of the type. The servers put a marked type beside the
  names `selected f(M)`, because it is no function that ran: `used` in an answer does not have it.
- **The key of such a name** is the code of the slot `type Box`, which is the description.
- **Why:** the code of no function has the abstract types above `Box`. The code of `value isa Shape` is the same after `struct Box <: Shape` became `struct Box`, and so is
  the code that makes the `Box`. Without the name, a kept result of the old program stayed valid.
- **What needs no mark:** a call that selects its method has the key of its row. `===` and `objectid` read only parts of the description that also change the code
  that makes the value.
- **Rejected:** a row in the table of selections for each `isa`. An `isa` then costs a search in this table, in place of the write of one byte.
- **Cost:** a test also runs again when another part of the description changes, such as a new field of `Box`. The test made a value of this type, so mostly its code changed too.
- **Shown by:** the test "a new supertype runs again only the tests that read the supertypes of the struct" of [ServerTest.jl](../../test/ServerTest.jl) and of
  [NewServerTest.jl](../../test/NewServerTest.jl), and the comparison `proof`, whose random edits change the abstract type above a struct.

## 108. `===` with two values of open types compares them by the descriptions of their types

**Built** in part 3 of step 2 of the same plan, which gives this compare to the run process. The form of the description is **a proposal** of the
assistant.

- **The description** of a type has two more parts after its supertypes: how `===` compares two values of the type, by their addresses or by their
  contents, and the place and the size of each part of a value that is no pointer. A struct that can not change adds the parts of its fields.
- **The run process** compares two values as Julia does: they have one type, and a text has the same bytes, a number, `Nothing` and a struct that
  can not change have the same parts and the same values at their pointers, and each other value has the same address.
- **Why:** a box comes from memory that can hold old bytes, and a store of a struct in LLVM does not write its padding. A compare of the whole box
  can then find two equal values different.
- **Rejected:** a compare of the whole box after a fill with zeros. Each box then costs a fill, and LLVM does not promise the bytes of the padding
  after a store.
- **Rejected:** a function of the compiler for each type that compares two of its values. Each type then needs one more slot, and its description
  the slot of the function.
- **Two values of a struct with a field of an open type** need the run process only for these fields. The code compares the fields of exact types itself, and calls the same function
  with the addresses of the two fields. So a struct such as `PaintKey(text::String, paint::Paint)` is a key of a set and of a dictionary.
- **Cost:** a call of the run process for each `===` of two values of open types, and for each field of an open type. A description has two numbers more, and two for each part.
- **Shown by:** `run_open_identity` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which compares each two of 21 values with `===` and
  gives the result of stock Julia. It found that a field of type `Any` must count as a pointer, not as a part.
  [StructIdentityTest.jl](../../test/StructIdentityTest.jl) compares structs with such fields.

## 109. A method of a type is a method of its struct, and the default constructor is one of them

**Built** in part 4.1 of step 2 of the same plan. **The owner** approved methods of a type with section 4 of the plan. The form in the store and in
the compiler is **a proposal** of the assistant in "The design of part 4" of the plan.

- **In the store,** `function Row(item::Label)` is a method thing whose owner is the struct thing `Row`. So the name `Row` stays with one thing,
  and the struct has its fields and its methods as members. A content names the fields, and the store writes only these with it.
- **A struct that goes away while a method of it stays** leaves its thing to the methods: the thing is a function now, with its name and its
  number. This holds for a whole text that drops the struct, with or without the number in the method, and for a load of files without the
  struct. A method without a number in a whole text that defines a struct with its name belongs to this struct, also when another thing is a
  function with this name. This point is **a proposal** of the assistant, made when the merge with the conditions gave the random comparisons
  other programs.
- **An inner method** is a method that calls `new`. In Julia only a method inside its struct can call `new`, and each such method makes the value
  with `new` or calls one that does. So the content holds the fact, and the store needs no field for it.
- **The default constructor** is the made slot `new Row(String, Int)`, with the types of the fields. Its tree is
  `function Row(text::String, count::Int) return new(text, count) end`, which the compiler makes from the fields. A struct with an inner method
  has none, as in Julia.
- **A call `Row(x)`** selects from the methods of `Row` and the default constructor, as each other call does: the compiler for exact types, and
  the run process for values of open types. When the compiler selects the default constructor, the code makes the value in place. A struct
  without a method of its own keeps the checks of its fields and their messages.
- **`new`** is a function of the language. In a method of a struct, it makes the value from the fields, with the checks of the default
  constructor. A method with exactly the types of the fields must call `new`, because it takes the place of the default constructor.
- **Why:** the default constructor then needs no rule of its own in the selection, in the code, in the record of a test and in the run process.
  A method of a type changes the result of a test only where it wins, as each other method does.
- **Rejected:** a field of the method thing that says that it stands inside its struct. The content already says it.
- **Rejected:** a function thing `Row` beside the struct thing `Row`. A use of the name then means two things.
- **Cost:** a call of a struct asks for the trees of the methods of the struct, to find an inner method. A program can not have a function with
  the name `new`, which Julia allows outside of a struct.
- **Shown by:** `run_type_methods` and `fail_type_method` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which give the result of stock
  Julia, the test "a method of a struct, the default constructor and `new`" of [CheckerTest.gl](../../test/CheckerTest.gl), the tests "a method
  of a struct" of [BinderTest.jl](../../test/BinderTest.jl), [LoadTest.jl](../../test/LoadTest.jl) and [WholeTextTest.jl](../../test/WholeTextTest.jl),
  and the test "a method of a struct runs again only the tests whose selection it changes" of [ServerTest.jl](../../test/ServerTest.jl) and of
  [NewServerTest.jl](../../test/NewServerTest.jl).

## 110. A method that calls `new` stands inside its struct in the text

**Built** in part 4.2 of step 2 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). The points are
**a proposal** of the assistant in part 4.2 of the plan. The store does not change: decision 109 holds.

- **The parser** reads `function ... end` in the body of a struct as a method. A function inside a function stays outside of the language.
- **The reader** keeps the methods in the tree of the struct while it reads the comments, so each comment goes to its node in the order of the
  text. Then it makes a definition of each method, after the definition of the struct. A comment above a method belongs to the method, and a
  comment after the last method belongs to the last lines of the struct. A function inside a struct must have the name of the struct.
- **The text of a struct** holds each inner method of the same group: the fields, an empty line and each method, and then the comment of the last
  lines. This holds for `show`, for the text of a group and for the files of a program. The text of a group does not write such a method again.
- **An inner method in another group** stands alone in the text of its group, so each file gives each thing its group again.
- **A method inside a struct that does not call `new`** is read as each other method of the struct, and the printer writes it after the struct.
- **The text of a definition** that Julia code takes from a reading is `get_read_definition_text`: the part of the text, or the print of the tree for a
  struct with methods inside it and for these methods.
- **Why:** Julia reads an inner method only inside its struct, so a program of the language is a program of Julia again. The store keeps one form
  for all methods, so the binder, the load, the merge and the queries stay as decision 109 made them.
- **Rejected:** a rule that moves an inner method into the group of its struct. Each edit, each merge and each load would have to keep it.
- **Cost:** the text of a struct is made again when one of its inner methods changes. Julia does not read a file with an inner method in
  another group than its struct, and a struct with a method inside it that does not call `new` keeps its default constructor, which Julia does
  not give it.
- **Shown by:** `run_inner_methods` and `fail_inner_method` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which give the result of stock
  Julia, the test "a method inside its struct is a definition of its own" of [ReaderTest.jl](../../test/ReaderTest.jl), and the tests "a method
  of a struct" of [BinderTest.jl](../../test/BinderTest.jl), [LoadTest.jl](../../test/LoadTest.jl) and [WholeTextTest.jl](../../test/WholeTextTest.jl).

## 111. `hasmethod` asks the selection of the compiler, or the run process with the block `has f(T)`

**Built** in part 5.1 of step 2 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **The owner**
approved `hasmethod` with section 4 of the plan. The form and the way to the answer are **a proposal** of the assistant in "The design of part 5"
of the plan.

- **The form** is `hasmethod(f, Tuple{T1, ..., Tn})`. `f` is the name of a function, or of a struct with an inner method, and each `Ti` is a
  written type or `typeof(x)` of a variable. The name `f` is a use of the function, so the binder, `rename` and `uses` see it.
- **The meaning** is that of Julia: one method whose types are above the types at each place wins. This is the answer of `ASK_SELECTION` for the
  slot `f(T1, ..., Tn)` with one line.
- **When the compiler knows each type,** the answer is a constant of the code. Two methods without a winner are an error, as for a call with
  exact types.
- **With `typeof(x)` of a value of an open type,** the code gives the run process the type at each place and the block `has f(T)`. This block has
  the form of `methods f(T)`, with the place of each method in place of its entry, and it needs no result type. `has_method` of the run process
  finds the winner as `select_method` does. When no method fits, it gives `false`, and the table gets a row with the entry 0. A call that finds
  such a row stops as on a miss. Two methods without a winner give `false` too, or end the run where Julia can have a winner
  ([decision 106](#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)).
- **The record of a test** gets each new row of `has_method` too, also a row without a method, so a new method runs a test again where it changes
  the answer.
- **A type that does not exist** has no number, so the block can not have a method with such a type. This method blocks the function that asks, as
  it blocks a function that calls it, and each other function runs. An error in the body of a method blocks no question.
- **Why:** the question and the call have one rule and one table. The block of a call needs the result types and the entries of the methods, and
  the question needs neither, so a method with an error in its body does not stop a question.
- **Rejected:** the block `methods f(T)` for the question. Its code needs the result type of each method, and its entries compile code that the
  question never calls.
- **Rejected:** `false` for each two methods without a winner. The rule of the language finds no winner for some pairs where Julia finds one, so `false` can be another answer than that
  of Julia.
- **Cost:** a struct with the default constructor is refused, because Julia converts each value for it. A union at another place of a question
  that the run process answers is refused, because a union has no description. The start of each function with such a question has memory for
  its types.
- **Shown by:** `run_hasmethod` and `fail_hasmethod` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which give the result of stock Julia,
  the test "a hasmethod that the run process answers gives false without a winner, and stops where only Julia has one" of [LanguageTest.jl](../../test/LanguageTest.jl), the
  test "hasmethod asks whether one method takes the types and wins" of [CheckerTest.gl](../../test/CheckerTest.gl), and the test "a new method
  runs again only the tests whose hasmethod it changes" of [ServerTest.jl](../../test/ServerTest.jl) and of
  [NewServerTest.jl](../../test/NewServerTest.jl).

## 112. A call that can stop the run for two methods without a winner gets a warning

**Built** in part 5.2 of step 2 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **The owner**
approved the message with section 6 of the plan: "a message that names both". The search, the word and the fields are **a proposal** of the
assistant in "The design of part 5" of the plan.

- **Where:** a call with values of open types, and a `hasmethod` that the run process answers. When a list of types that its values can have fits
  two methods and none of the methods that fit accepts fewer types than both, the run stops there.
- **The search:** for each pair of methods that can fit the call and of which none accepts fewer types than the other, the meet of the call and the
  two methods at each place. A type has one chain of supertypes, so the meet of two types is the lower one, and a union gives the meets of its
  members. The checker asks `ASK_SELECTION` for each list of meets, at most 64 for each call. The first list with two lines or more gives the
  warning.
- **Nothing is missed:** when a list of exact types has no winner, two of the methods that fit it are such a pair, and `ASK_SELECTION` of their
  meets has both of them. A warning can name meets where a third method wins for each list of exact types below them, as
  `Test.detect_ambiguities` of Julia reports a pair when no one method covers its meet.
- **A warning blocks nothing.** The function has its result type and its code, and the program runs. The answer of `ASK_FUNCTION` holds the
  warnings beside the errors, with their nodes. The answers of `edit` and `load` have the field `warnings` beside `errors` when the program has a
  warning, with the slot, the line and the message of each one. The server in the language finds these functions in the list `LIST_WARNINGS` of
  the store.
- **Why:** the agent reads the message before a test runs into the stop. The meets need no list of the structs below a type, so a new struct
  checks no caller again.
- **Rejected:** a list of the exact types below each meet. The store has no question for it, and such a question would check each caller again
  at each new struct.
- **Rejected:** the word "note". A note is a comment beside the tree, and `note` is a field of the answer of an instance.
- **Cost:** each check of a call with values of open types looks at each pair of methods that can fit it. For most pairs, this is a look at the names of the types only: two names, such as those
  of two structs, share a value only when one of them is above the other, and what stands in braces does not matter. So the compiler makes the names above each type one time for each method
  (`list_name_chains` of [TypeMatch.gl](../../compiler/TypeMatch.gl)), and compares the types of a pair only when no place has two such names. The block of the methods for the run uses the same
  look. In the first `set` of a converted editor with 5,515 definitions, where functions have hundreds of methods, this look saves 127 of 825 G instructions, and 8 of 42 s with 8 processors. A call
  with more than 64 lists of meets gets no warning for the later ones.
- **Shown by:** the test "A warning for a call with open values that fits two methods without a winner" of
  [CheckerTest.gl](../../test/CheckerTest.gl), and the test "an edit gives a warning for a call that fits two methods without a winner, and the
  program runs" of [ServerTest.jl](../../test/ServerTest.jl) and of [NewServerTest.jl](../../test/NewServerTest.jl).

## 113. A request runs at its safety level

**Built in [LlvmText.gl](../../compiler/LlvmText.gl), [CodeText.gl](../../compiler/CodeText.gl), [OpenProgram.gl](../../server/OpenProgram.gl),
[Command.gl](../../server/Command.gl) and [Build.gl](../../server/Build.gl)** by step 5 of
[a method says what it requires and provides](../../plan/done/a-method-says-what-it-requires-and-provides.md). **That the safety level is a setting
of a run, with the levels 0 to 2, and that each condition has a level of its own: the owner, 2026-12-19. The way a request gives the level, the
readers of a setting in the store, and the table of the conditions in an executable: a proposal.** A condition has the level 1 for a `requires` and 2
for a `provides`, unless its text gives another one. A run at a level has the checks of each condition with this level or a lower one:

```julia
function search(values::Vector{Int}, value::Int)
    requires(is_sorted(values), 2)                   # runs at level 2
    requires(length(values) > 0)                     # runs at the levels 1 and 2
    ...
end
```

```
giulia test main                 each condition
giulia test main --safety 1      each condition with the level 1
giulia test main --safety 0      none; the checks of the language, such as an index outside of an array, run at each level
```

- **The level is a setting of the compiler,** `safety level`, which only a method with a condition reads. The text for LLVM has only the checks that
  run, and a copy does not count the nodes of a condition that does not run. So a method at level 0 has the code of the same method without its
  conditions, and a method without a condition has one key for the three levels. A test result is kept under the keys of the code that ran, so the
  results of two levels are apart.
- **A request gives the level to the program of its copy of the holder.** `test`, `explain`, `run`, `start` and `build` take `--safety <level>`. The
  request sets the input of the setting and updates the program. The copy writes no answer of the check, and a program at the level of a request
  refuses to write one, so the check of a branch keeps the level of the process.
- **The store keeps the readers of a setting.** A setting is not stored, because the settings of the process are a part of the hash of the compiler.
  Without its readers, the input of one request marks no stored answer that read the setting.
- **An instance keeps its level** in its start message and in its state, so each `evaluate` and `update` compiles at this level.
- **A build below level 2 runs the tests at its level first,** because the tests must check the form of code that people run
  ([decision 67](#67-an-executable-has-the-same-form-of-code-as-the-tests)). An executable has the texts of the conditions that its code checks, with
  the names of the program of its build, because it has no server that puts in the names of now.
- **Rejected:** a check of its own in the store for each level. Each level then needs a check of each program, also when no condition changed.
  **Rejected:** a level of the server process only. An agent then needs a server for each level.
- **The server in Julia refuses `--safety`,** as it refuses `build` and `start`. It runs at the level of `GIULIA_SETTINGS`.
- **Cost:** a request at another level answers again each question that read the setting, in the copy of the request: the code of each method with a
  condition and of each caller that holds a copy of it. The store has one more row in `readers` for each record that read a setting.
- **Shown by:** "a request runs at its safety level" in [NewServerTest.jl](../../test/NewServerTest.jl), and "an executable checks the conditions of
  its safety level, with their texts from the build" in [BuildTest.jl](../../test/BuildTest.jl).

## 114. The print reads a type in its description, and the name of the type beside the table

**Built** in part 5.3 of step 2 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **The owner** chose
on 2026-12-19 that the description of each type in the run process holds what the print needs, and on 2026-12-20 that the server gives the name
of each type with its entry, and the run process keeps the names beside its table (option B). Also on 2026-12-20, the owner chose that each
run process gets the names beside its table, and not only the instance. The form of the part, `objectid` of an open value, which names a run
process gets, and the walk of `update` are **proposals** of the assistant in "The details of the print" and "The design of option B" of the
plan.

- **The part for Julia** comes after the parts of `===` in the description that `Description.gl` writes: the kind of the value, the type number
  of the type itself, the number with which `objectid` starts for the type, then for an array the type number of its elements, or for a struct
  the count of its fields and, for each field, its offset and the type number of its type. The kinds are those of the plain types, an array, a
  struct, a struct that can change, `Nothing`, a type, and an open type. A union has a description of the kind of an abstract type. The part
  holds no name, so the code of a description is the same in each store.
- **The description names the slots** of the types of its fields and of its elements. So the code of a request that reaches the type of its value
  reaches each type that the print can meet, and the table of the instance has their descriptions.
- **The names** of the types lie beside the program table, one for each slot of a type: the name that Julia prints. The server writes them
  after the table entries, as a count, then the slot, the size and the bytes of each name. Each run process gets them: the instance with each
  request, for the types that the code of the request reaches; a run of tests, a traced run and a run of a program with their entries; an
  executable and the seed of the server in their files.
- **Which names:** each run process gets the names of now, because the print of a program writes them into a text that the program can read
  ([decision 181](#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language)). An `update` gives an instance the names that changed, and a kept test result has the names that its run wrote in its key.
- **A broken `provides`** gives the address of the result as a value of an open type, and a method without a result gives that of `nothing`. The print reads
  the value through the table, as for the value of a request. The compiler in Julia gives each type the number 0, so its fault has no value.
- **The print** reads the descriptions through the program table, and the names through the machine at the start of the table. It reads the
  type number of a value in a place of an open type in the 8 bytes before the value. The answer of a request names the slot of the type of its
  value, and the request sends its number to the instance. `nothing` prints `nothing`, and a type prints its name, as `repr` of Julia.
- **`objectid` of a value of an open type** calls `compute_open_object_id` of the run process. It reads the description of the type of the value
  and gives the number that the code of the exact type gives: the hash of a text, the number of an array or of a struct that can change, and for
  each other value the mix of its bits with the number of its type. A struct that can not change starts from its type number. A field of an open
  type in a struct that can not change uses it too. `nothing` has no bits, and the bits of a type are the address of its description.
- **`update`** goes into each struct below the type of a variable or of a field of an open type: the members of a union, or each struct of the
  program below an abstract type or `Any`. So it refuses an update when a struct changed that a value in such a place can be.
- **Why:** a value of an open type carries only the number of its type, so the run process must find all else from this number. The table of the
  instance already holds the descriptions. A name in a description was the long number of a thing, which is other in each store, so one program
  gave other code in two stores, against decision 81.
- **Rejected:** a list of all the types of the program in the description of each request, from a new question. The description in the table
  serves the print, `objectid` and the report of a fault with open values. Also rejected: a mark of the slot in the printed text, which the
  server changes into the name (option A), and the long numbers in the descriptions, with a change of decision 81 (option C).
- **Cost:** each description has five words more, and two words for each field of a struct. A request that gives back a struct reaches the
  descriptions of the types of its fields. Each request to a run process carries the names of the types that its code reaches.
- **Shown by:** the test "the print is the one of Julia" of [InstanceTest.jl](../../test/InstanceTest.jl), with values in places of `Any`, of an
  abstract type and of a union, `nothing`, types and a value that holds itself; `run_open_object_ids` of
  [LanguageProgram.gl](../../test/LanguageProgram.gl), which gives the result of stock Julia; the tests "after update a call with an open value
  takes the new method that wins, and update is refused for a struct below an open type" and "the print of an instance names each type as the
  program names it now" and "a broken `provides` in a request names the struct of its value as the program names it now" of
  [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl); a broken `provides` with a struct value in "a broken `provides` prints a struct
  value as stock Julia prints it" of [LanguageTest.jl](../../test/LanguageTest.jl), in `test` and `explain` of both servers before and after a
  rename and in a run of a program in [NewServerTest.jl](../../test/NewServerTest.jl), in a run of a program of the server in Julia in
  [ProgramRunTest.jl](../../test/ProgramRunTest.jl), and in an executable in [BuildTest.jl](../../test/BuildTest.jl); a name outside the table
  in "a wrong request is an error, and not a result" of [TestRunTest.jl](../../test/TestRunTest.jl); [CloneTest.jl](../../test/CloneTest.jl),
  which starts a clone from the seed in git, which has the names; and the code of one program in two stores in "two stores build one program
  with a `provides` about a struct to the same bytes, and the reason has the name of the struct" of [BuildTest.jl](../../test/BuildTest.jl).

## 115. The report compares a value of an open type by its type and its value, and a call that selects its method is a call of the report

**Built** in part 5.4 of step 2 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). The plan, which the
owner approved, gives the report of a fault with open values to part 5. The points below are **proposals** of the assistant in "The details" of
part 5.4 of the plan, written on 2026-12-20 before the code.

- **Two values of an open type are the same** when they have one type and the same value of this type. The comparison reads the number of the
  type in the 8 bytes before the value, as the print does. A text, an array and a struct that can change are the address in the place, and each
  other value is in a box at this address. Two values of `DataType` are the same when they name the same type. A value of another type than
  before is a difference, and the report describes each value with its own type.
- **The kinds of the comparison** get `TYPE_OPEN`, the kind of `Any`, of an abstract type and of a union, and `TYPE_DATA_TYPE`, the kind of
  `DataType`.
- **The way to a place** goes through a value of an open type with the type of the value, such as `result[2].size` in a `Vector{Shape}`.
- **The traced code of `open f(M)` and of `boxed f(M)`** calls the method through the table, with no copy. So a changed method that a call
  selects runs its traced code, and the report sees its call.
- **A changed block makes its call a changed call.** When the block `methods f(T)` is not the same in both programs, the server marks
  `select f(T)` as changed, and only then does `select f(T)` get traced code. This code tells the machine the start and the end of the call,
  with the pointers that it gets as its arguments and the result of the method. So a new method that wins and a method that is gone give a
  difference in the call that selects, such as `area(Ring(1))` with `3` before and `5` now. In the same way, a function that asks `hasmethod`
  in the run is a changed call when its block `has f(T)` is not the same in both programs.
- **A call of `select f(T)` is a call of `f`.** The report names it with the name of the function. Its record in the stack has the expression
  `SELECTION_NODE`, because it computes none. The list of callers skips it when the method that it selected waits in the list, because they are
  one call of the program. The arguments of `select f(T)` have no names, so a place in them starts with `argument 1`.
- **The data of a traced run:** the slots of types and the blocks `methods f(T)` and `has f(T)` that the code that ran reaches have their
  normal code in both tables, because a call that selects reads them. The server sends the types that this code reaches, with each type that
  they hold. A value can only have a type whose number the code that ran writes, so these are all the types that a value can have. Each type has
  the number of its slot `type X`, because the 8 bytes before a value hold this number.
- **The walk of the callers** goes through the slots of a selection in both servers. So a function that calls a changed method through
  `select f(T)` gets traced code, and the report lists it among the callers.
- **Why:** without the traced code of the entries, a changed method that a call selects ran without its trace, and the comparison did not see
  its call. Without a changed `select f(T)`, a new method that wins changed the run, and the report said only "the two runs differ, and no
  changed function did it". A value of an open type carries only the number of its type, so the comparison needs the type of each value that
  it can meet.
- **Rejected:** each slot `type X` of the program in each request, because the types that the code that ran reaches are enough. Also rejected:
  traced code for each `select f(T)`. A call whose block did not change selects the same method in both runs, so its normal code serves both
  tables.
- **Cost:** a call that selects with a changed block has a record in the stack in a traced run. Each traced run gets the blocks and the types
  that its code reaches.
- **Shown by:** the test "a value of an open type, and a call that selects its method" of [ExplanationTest.jl](../../test/ExplanationTest.jl),
  with a changed method that a call selects, a result of an open type with another type, an element and a field of an open type with another
  value, a number and a text in a box of `Any`, a type as a value, a method that is gone, a new method that wins, a place in an argument of a
  call that selects, a new method that changes the answer of `hasmethod`, and the callers of a call that selects; and the test "a report with values of open types and calls that select their
  method is the same as that of the server in Julia" of [NewServerTest.jl](../../test/NewServerTest.jl).

## 116. The compiler checks the conditions of its own source

**Built** in part 1 of step 6 of [a method says what it requires and provides](../../plan/done/a-method-says-what-it-requires-and-provides.md).
**That the conditions of step 1 go into the source of the compiler: the plan, which the owner approved. Which ones stay out, and the way the
compiler in Julia runs them: a proposal.**

- **Which conditions:** those that the assistant wrote for 50 methods in step 1 of the plan, and that the plan can say. The compiler checks each one
  by rule 2 ([decision 105](#105-a-condition-only-reads-and-the-summary-of-a-method-says-what-the-method-can-change)) in the compiler program and in
  the server program, because a file of `compiler/` belongs to both. A condition that it refuses in one of them stays out. The form `--source` of
  [conditions-of-50-methods.jl](../../probe/conditions-of-50-methods.jl) writes them, and its list `LEFT_OUT` names those that stay out, with
  the reason.
- **Where they run:** at level 2 in each place where the compiler runs: in its machine code in the package, in the compiler in Julia, and in the
  server in the language, which compiles the files of `compiler/` too. [CompilerInJulia.jl](../../src/CompilerInJulia.jl) includes each file
  through `add_condition_checks` of [ConditionChecks.jl](../../src/ConditionChecks.jl), which stock Julia uses for a program of the language too.
  So a broken condition stops the build of the package, and not only a later run.
- **Why:** the compiler is the largest program of the language, and its tests run each day. Its conditions show what stage 1 gives: the count of
  the faults of step 6 puts random faults into it, and measure 6 is the cost of its checks.
- **Rejected:** a `requires` and a `provides` that do nothing in Julia. The machine code of the compiler comes from a run of the compiler in
  Julia, so a fault there would reach the machine code without a stop.
- **Cost:** a call of a method with a condition runs its checks at each level of the compiler, which is 2. Measure 6 of the plan has the time.
- **Shown by:** the kind `compiler` of [comparison/](../../comparison/compare.jl), where the machine code of the compiler and stock Julia compile the source with its
  conditions, and each test file, which runs the machine code of the compiler with its checks.

## 117. The answer about a method has two layers: the check of its body, and the rules that need facts

**Built in [Question.gl](../../compiler/Question.gl), [Checker.gl](../../compiler/Checker.gl) and [Keyword.gl](../../compiler/Keyword.gl)** by step 1
of [the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **That the body of a method has an
answer of its own, and that the answer about a method adds the errors of the rules that need facts: the owner, 2026-12-20. The form of the two
answers: a proposal.** Two questions give the answer about a method:

- `ASK_BODY` checks the body. Its answer has the result type, the called slots, the warnings and the parts of the code, or the errors of the check.
  It reads no fact about a method. `ASK_RESULT_TYPE` reads the type of a method without a written result type from it.
- `ASK_FUNCTION` reads the answer of `ASK_BODY` and runs each rule that needs facts. When no rule finds an error, its answer is the answer of the
  body. Else its answer has the errors of the body and of the rules, and no code. One of the rules is that a condition only reads
  ([decision 105](#105-a-condition-only-reads-and-the-summary-of-a-method-says-what-the-method-can-change)). The code of a method, the list of the
  faults of a program and each server ask `ASK_FUNCTION`, so one answer has all errors of a method.

```julia
function a(values::Vector{Int})::Bool
    push!(values, 0)
    return b(values) > 0
end
function b(values::Vector{Int})
    requires(a(values))          # error: this call can change values, and a `requires` keeps `!writes`
    return 1
end
```

The type of `b` comes from its body, which reads only the written type of `a`. The rule of the condition then asks the summary of `a`, which asks
the type of `b`, and this answer is there.

- **Why two layers:** a fact about a method needs the types and the calls of each method that the method reaches. With the rule in the answer that
  gives the type, the type of `b` waits for the summary of `a`, and the summary of `a` waits for the type of `b`. The questions then see a circle
  that the types do not have, and `b` gets the error of a method that calls itself and has no written result type. The facts of a cycle of calls
  need the calls of all methods, so each method with a condition would stand in such a circle.
- **The reach of an edit:** an edit that changes a fact of a method computes again only `ASK_FUNCTION` of each method whose condition reads the
  fact. `ASK_BODY` of that method keeps its answer, so its result type and the answers of its callers stay.
- **A circle of types stays an error:** when no method of a cycle of calls has a written result type, `ASK_BODY` gives each one the error. A
  rule that needs facts adds no error to an answer from such a circle.
- **A record of a compiler before the two layers:** in such a record, a result type read the answer about a method. The comparison of a record
  asked its questions in their order, and the versions of the functions of the compiler were its last question. So a server that checked a
  stored program again asked the answer about a method for a result type, this answer asked the facts, and the facts asked the result type: a
  circle that the program does not have, with answers from a circle for the cycles of the whole program. Now the comparison looks at the
  versions of the functions first (`compare_reads!`). A record of other functions does not fit, and none of its questions is asked.
- **Rejected:** a rule of the language that a method with a condition needs a written result type. It also ends the circle, but the agent then
  writes a type that the compiler can find, and each later rule that needs facts needs such a rule of the language again.
- **Cost:** one more question for each function. Its answer is the text of `ASK_BODY` when no rule finds an error, and equal texts have one
  number ([decision 26](#26-an-answer-is-a-text-and-equal-answers-have-one-number)), so a store keeps the text one time. A method with a condition
  is checked two times: one time for its body, and one time for the rule, which needs the types of the nodes of its conditions. The source of the
  compiler has 46 such methods of 1,123.
- **Shown by:** "Conditions" in [CheckerTest.gl](../../test/CheckerTest.gl), with a condition that reaches its own method, and "An edit
  that lets a function write" in [QuestionTest.gl](../../test/QuestionTest.gl), which names the bodies
  that the compiler checked again apart from the functions whose rules it ran again. "the comparison of a record looks at the functions of the
  compiler first" in the same file, and [CloneTest.jl](../../test/CloneTest.jl), where the seed in git is a compiler before the two layers.

## 118. The cycles of calls are data, and a summary reads the summaries of the methods that its method calls

**Built in [Cycle.gl](../../compiler/Cycle.gl), [Summary.gl](../../compiler/Summary.gl) and [Question.gl](../../compiler/Question.gl)** by step 1 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **That the cycles of calls are data, from
one question over the calls of all methods with an input that lists the methods, and that the facts of a cycle come from the local facts of its
methods and from the facts of the cycles that it calls: the owner, 2026-12-20. The questions and their answers: a proposal.** This replaces the
rule of step 4 of the conditions, that a summary reads the local facts of each method that its method reaches and never another summary.

- `ASK_METHOD_GROUPS` and `ASK_GROUP_METHODS` are inputs: the methods of the program are in 256 groups, by the hash of the text of their slots.
  The first one gives the groups that have a method, and the second one the slots of the methods of a group. `update_program!` gives each group
  with a method that came or went one new text. The groups are about the whole program, so no thing holds them. A server that checks a stored
  program again with another compiler gives them from the things of the program ([OpenProgram.gl](../../server/OpenProgram.gl)), so a check of a
  compiler without the groups gets them too.
- `ASK_CALLS` gives the methods that a function calls, from the answer about its body.
- `ASK_GROUP_CALLS` gives the calls of each method of a group.
- `ASK_CYCLES` gives each set of methods that reach each other through calls, and each method that calls itself. It reads the calls of each
  group, and of each slot without a definition that a method reaches, such as a method of default values.
- `ASK_CYCLE` gives the cycle of one method, or nothing.
- `ASK_CYCLE_FACTS` solves the local facts of the methods of one cycle together, with the summary of each method that they call outside of the
  cycle, until no summary changes. [Decision 261](#261-the-facts-of-a-cycle-of-calls-do-not-depend-on-the-names-of-its-methods) has the
  order of this work.
- `ASK_SUMMARY` of a method in no cycle solves its local facts one time, with the summary of each method that it calls. For a method in a cycle,
  it is its part of the facts of the cycle.

```julia
function first_step(values::Vector{Int}, count::Int)::Int     # ASK_CYCLE: first_step(Vector{Int}, Int) and second_step(Vector{Int}, Int)
    if count == 0
        return 0
    end
    return second_step(values, count - 1)
end
function second_step(values::Vector{Int}, count::Int)::Int    # the same cycle; the facts of the cycle: each of the two can change argument 1
    push!(values, count)
    return first_step(values, count)
end
function start(values::Vector{Int})                           # ASK_CYCLE: nothing; its summary reads the summary of first_step
    return first_step(values, 3)
end
```

- **Why:** with the rule of step 4, each summary solved all methods that its method reaches. For the 1,120 methods of the compiler this was
  233,552 reads of local facts and 1,157,526 solutions of a method, in 2.57 s, which is 7.0 times one check of the compiler. With the cycles as
  data, each method is solved with its cycle only: 2,305 solutions for 1,143 methods, in 0.026 s. The local facts and the summaries of all
  methods then take 0.35 times one check.
- **No summary waits for itself:** a method outside of a cycle that the cycle calls can not reach the cycle, because it would be a method of the
  cycle then. So a summary reads only summaries of methods that can not reach its own method.
- **A new cycle keeps no old answer:** an edit that adds a call gives `ASK_CALLS` another answer. `ASK_CYCLES` computes again, `ASK_CYCLE` of
  each method of the new cycle changes, and each summary of these methods solves again, with all methods of the cycle. The rule of step 4 was there
  to prevent an old answer in this case.
- **The reach of an edit:** `ASK_CYCLE` of a method outside of a new cycle keeps its answer, so its summary solves again only when a summary that
  it reads changed. An edit of a body that adds no call and removes none computes no cycle again.
- **When the cycles are wrong:** the questions then see a summary that waits for itself, and each summary of that circle says that nothing is
  known. So a fault in the data of the cycles can make a fact unknown, and can not make it wrong.
- **Rejected:** one solution of all methods of the program, which each summary reads: an edit of one body then solves the whole program again.
  **Rejected:** cycles that the questions find while they compute. An answer from such a circle has no record, so each edit that can reach it
  computes it again.
- **The groups: a proposal.** Without them, `ASK_CYCLES` reads one answer for each method. Its record and each comparison of it then have the size of
  the program: with 10,000 functions, an edit that changes a call paid 45 million instructions for the write and the read of this record. With the
  groups, `ASK_CYCLES` reads at most 256 answers, and an edit reads the calls of one group. **Rejected:** a question of a group that reads the
  bodies of its methods. It needs no question for the calls of a method, but each edit of a body then reads all bodies of the group.
- **Cost:** two more questions for each function: its calls and its cycle. An edit that changes a call computes all cycles from the texts of the
  groups. With 10,000 functions, an edit that no test reaches and that changes a call costs 34.5 million instructions, and a profile shows about
  20 million of them in the cycles. It takes 8.4 MB of new values, against 0.33 MB for an edit that keeps the calls, so a search for free memory
  comes after fewer edits. The search for the cycles reads the calls of the whole program, so its cost grows with the program: a program of
  100,000 methods needs the cycles inside each group, and a question for the cycles between the groups. `ASK_CYCLE` and each answer above it stay
  as they are then. A summary that reads other summaries is exact only as far as the calls of `ASK_CALLS` hold each call of the local facts.
- **Shown by:** "the cycles of calls are data, and a summary reads the summaries of the methods that its method calls" in
  [QuestionTest.jl](../../test/QuestionTest.jl), with a method that calls itself, a cycle through a method of default values, and three edits that
  make a cycle, change a method outside of it and end it. [fact-costs.jl](../../probe/fact-costs.jl) compares the summary of each method of the
  compiler and each cycle with a solution of its own from the local facts: no difference. "a check by another compiler keeps the
  methods of the groups of the program" in [NewServerTest.jl](../../test/NewServerTest.jl) has the methods after such a check and an edit. "an edit
  changes only the groups of the methods that came or went" and "a group has the calls of each of its methods" show the groups.

## 119. A computation names each answer that it needs, when the names do not come from the answers

**Built in [Question.gl](../../compiler/Question.gl)** by step 1 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **A proposal.** A computation that needs an
answer of a chain stops, and a loop finds that answer and starts the computation again
([decision 27](#27-a-question-that-waits-stops-and-a-loop-continues)). `ask_each` asks a list of questions of one kind. When answers are missing,
the computation gives the loop all of their questions: `needed` of the `Worker` has the first one, and `also_needed` the others. `search_answer!`
finds each of them, one after the other, and then starts the computation again.

- **Why:** the question of the cycles reads the calls of each method, and the facts of a cycle read the local facts of each of its methods and the
  summary of each method that they call. With one start for each missing answer, a computation that reads n answers starts n times, and each start
  reads up to n answers. For the cycles of the compiler this is 1,141 starts with up to 650,000 small steps each. With `ask_each`, a computation
  starts one time for each round of names.
- **The local facts of a method** ask for the closures of the method together: the check of its body gives their types before a step asks for the layout or
  the slot of one. After an edit of a test with 50 closures, this computation starts 2 times and not 51 times. So the facts read the answer about a
  closure also when no step needs it. This answer is a part of the answer about the body, so it changes only when the body changes.
- **Only when the names do not come from the answers:** a computation that continues after a missing answer can ask a question that the real
  computation never asks. So `ask_each` gets its names before it asks, and `ask` alone names one question, as before.
- **The chain stays:** `open` has the questions that wait for each other, so the loop sees a circle as before. The other questions that a
  computation named stand in a list beside its question, and are no part of the chain until the loop starts one of them.
- **Rejected:** `update_program!` finds the calls of each changed slot before a question asks for the cycles. Each place that finds the answers of
  a program in an order of its own then needs the same step, such as the check of a stored program by another compiler, and the facts of a cycle
  need one more kind of question for each of its methods.
- **Cost:** one list of numbers for each open question.
- **Shown by:** the tests of [decision 118](#118-the-cycles-of-calls-are-data-and-a-summary-reads-the-summaries-of-the-methods-that-its-method-calls),
  whose questions use it, and the random comparison `questions`, where each kept answer is equal to a new one.

## 120. A fact of a method is yes, no or unknown, and its summary names the step of the method that is the cause

**Built in [Summary.gl](../../compiler/Summary.gl), [Question.gl](../../compiler/Question.gl) and [FactsAnswer.gl](../../server/FactsAnswer.gl)** by
step 1 of [the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **A proposal.** The summary of a
method has a value and a cause for each fact. The two facts are those that the rule of the conditions reads
([decision 105](#105-a-condition-only-reads-and-the-summary-of-a-method-says-what-the-method-can-change)): "reads only", which is no when the method can change an object of an
argument or the memory of the run, and "no effect outside of the program", which is no when the method reaches a C function without the pure
declaration.

- **Three values:** yes, no and unknown. Nothing is known about a method with an error, about a method that the compiler can not check, and about
  a method that calls one of them. A no is a claim that a step of the code shows, and an unknown is not. So a call that shows an effect outside
  makes that fact a no, also when another call of the method is unknown. "Reads only" is unknown when the objects of the method are not known,
  because the objects are its data. A rule that needs a yes refuses both, and
  its message can say which one it found.
- **The cause is a step of the method itself:** the first step of its local facts that made the fact no or unknown. It is a write, an effect
  outside, or a call of a method whose summary has this value. The cause 0 says that the method itself is the cause, as for a method with an error.
- **`giulia explain <branch> <method> --facts`** shows the facts. For a cause, the server reads the step in the summary of the method, then the
  summary of the method that the step calls, down to the method whose own write or effect is the cause. Each step has its line in the text that an
  agent reads ([server.md](../package/server/server.md#the-facts-of-a-method)).
- **One question for each fact:** `ASK_READS_ONLY` gives the value and the objects that the method can change, and `ASK_NO_OUTSIDE_EFFECT` gives
  the value. Their answers have no cause. So a reader of one fact is not computed again when a step moves, or when only the other fact changes.
- **Why not the whole way in each summary:** the summary of each method above then changes when a step moves in a method far below. With the own
  step, an edit that moves a step changes the summary of its method only. The summary of each caller is computed again one time and stays.
- **In a cycle of calls** the solution of the cycle keeps the first step that it finds. The methods of a cycle have the order of their names, so the
  same program gives the same cause. Another order can give another step, which is a cause as well: the probe solves the methods of the compiler
  in an order of its own and gets another step for 81 of 1,155 methods, each of them in a cycle.
- **Rejected:** a question of its own for the cause. The solution of the summary finds the cause with no more work, and a second question for each
  fact needs a record more for each method. *Also rejected:* the line of the step in the summary. A line changes with each line above it, and the
  number of a step changes only when the code before it gets a step more or less.
- **A limit:** a step in code that the compiler makes has no line: the code of a method with keywords for a call without them, and a method of
  default values. The entry names the method and what the step does.
- **Cost:** two numbers for each fact in a summary. The summaries of the 1,155 methods of the compiler need 0.027 s with the causes, as before,
  and 25.8 MB in place of 24 MB.
- **Shown by:** "a fact of a method is yes, no or unknown, and the question about a fact does not hold its cause" in
  [QuestionTest.jl](../../test/QuestionTest.jl), where an edit that moves a step computes the facts of no caller again, and "explain gives the facts
  of a method, each with its cause" in [NewServerTest.jl](../../test/NewServerTest.jl), with a way through calls, a cycle of calls, an error, and a
  method with keywords.

## 121. A method declares a fact with a statement, and its declarations are a third side part of its thing

**Built in [Parser.gl](../../compiler/Parser.gl), [Condition.gl](../../compiler/Condition.gl), [Merge.gl](../../compiler/Merge.gl) and
[StoreWrite.gl](../../server/StoreWrite.gl)** by step 1 of [the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md).
**That an agent can declare a fact, and that a declaration is data of the store: the owner, 2026-12-19. The statement, the form of the part, and
that the statement comes before the first fact that takes one: a proposal.** A method has a part `declares` beside `requires` and `provides`
([decision 103](#103-the-conditions-of-a-method-are-two-parts-of-its-thing)). The three are the **side parts** of a method. The part holds each
`declares` of the method as the printer writes it, with its comments, and it names an argument by its place.

```julia
function walk(node::Node, depth::Int)::Int
    requires(depth >= 0)                              # the part `requires`
    declares(terminates(decreases = depth))           # the part `declares`: declares(terminates(decreases = var"#2"))
    if depth == 0                                     # the content has no side part
        return 0
    end
    return walk(node.children[1], depth - 1) + 1
end
```

- **The statement** holds a list of facts, `declares(<fact>, <fact>(<values>), ...)` ([decision 370](#370-a-declares-holds-a-list-of-facts-and-a--says-that-something-can-not-happen)).
  It stands at the start of the body, after each condition.
  The fact and the name of a value are words of the language and no things. A value is an expression that reads the values of the call, as a
  `requires` does, so a use in it is a use of the method. No variable and no function can have the name `declares`.
- **A word that names no fact with a declaration** gets the error ``` `terminates` is no fact that a method can declare ```, and the checker
  checks each value as an expression. Each step of the plan gives its fact a declaration, with its values and its check at level 2. The first fact
  with one is "no effect outside of the program"
  ([decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)).
- **Why the statement comes with the part, and not with the first fact:** a program can then have the part. So the binder, the merge, the store
  and both servers have tests with texts, and the random programs of the comparisons have declarations. Without the statement only a test can
  fill the part. The text that `show` gives has no place for it then, so the next `set` of this text takes the part away.
- **The merge** works on the part alone, with the three rules of decision 103. A new body of one branch and a new declaration of the other one
  come together, and two new declarations give a conflict of the part `declares`.
- **The reach of an edit:** a declaration is in the tree of its method, which the body and the local facts of the method read. So an edit of a
  declaration computes them again, and an equal answer computes no summary again. The local facts hold what the method declares about each fact,
  so the summary of the method reads a declaration as each other local fact.
- **Stock Julia** runs a method without its `declares` ([ConditionChecks.jl](../../src/ConditionChecks.jl)).
- **Rejected:** the part in the store without the statement, for the reason above. **Rejected:** only the new form of the store in this step, and
  the part with the first fact. Then the step that brings the first fact also changes the binder, the merge and both servers.
- **Cost:** the store has the form 105, so an older server refuses it, and the seed is made again. The key of the table `contents` has a column
  `declares`. The new form also gives a kind of question the room 64 in the number of a stored question, in place of 32, because 29 of 31 kinds
  are in use. A program that has a variable or a function with the name `declares` gets an error of the reader.
- **Shown by:** "a `declares` stands after the conditions of a method" in [ReaderTest.jl](../../test/ReaderTest.jl), "the `declares` of a method
  is a part of its own" in [BinderTest.jl](../../test/BinderTest.jl), "the `declares` of a method merges as its conditions do" in
  [MergeTest.jl](../../test/MergeTest.jl), "A declaration that a method has no effect outside of the program" in [CheckerTest.gl](../../test/CheckerTest.gl), "A declaration of an effect" in
  [QuestionTest.gl](../../test/QuestionTest.gl), "the store keeps the `declares` of a method, and
  the answers are those of the server in Julia" in [NewServerTest.jl](../../test/NewServerTest.jl), and the random programs of the comparisons
  `binder`, `merges`, `loads`, `queries`, `texts`, `servers`, `store` and `exchange`.

## 122. A method declares that it has no effect outside of the program, and a test declares it without a statement

**Built in [Summary.gl](../../compiler/Summary.gl), [Checker.gl](../../compiler/Checker.gl) and [FactsAnswer.gl](../../server/FactsAnswer.gl), and
the check of a run in [LlvmText.gl](../../compiler/LlvmText.gl), [CFunction.gl](../../compiler/CFunction.gl) and
[Machine.c](../../runtime/Machine.c)** by step 2 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **The fact, that an agent can
declare it, that a test with an effect fails before it runs unless it declares the outside, and that level 2 ends a call of a declared method
that reaches C: the owner, 2026-12-19 and [decision 61](#61-each-test-is-deterministic). The two words, the memory of the run, the error of a
test, and the word of the machine: a proposal.** The fact "no effect outside of the program" is a no when the method reaches a C function
without the pure declaration of [decision 9](#9-a-library-is-a-definition), or `call_system` ([decision 192](#192-one-function-of-the-language-calls-the-system-for-files)). Processes and sockets go through C.

**What the system records or replaces is no effect outside (the owner, 2026-12-22):** a file that the library reads, the clock of the test, and its random numbers. They
are inputs of the result ([decision 62](#62-a-file-that-a-test-reads-is-an-input-of-its-result)). A process, the network, an environment variable, a write outside
of the temporary folder, and each other C function without the pure declaration stay outside. **Built** for the clock and the random numbers ([decision 180](#180-a-test-has-a-clock-of-its-own)),
**planned** for the files, with step 3 of [plan E](../../plan/pending/a-program-has-tasks-files-and-processes.md).

```julia
function show_shape(shape::Shape)                    # unknown by the compiler: the call selects its method when the program runs
    declares(!outside_effect)                      # yes by the declaration
    return describe(shape)
end

function test_output()                               # no; without the `declares`, the test has an error and does not run
    declares(outside_effect)                         # the test writes a line, to see it in the log
    write_line("a line")
    return true
end
```

- **The memory of the run is a thing that a method can change,** beside the objects of its arguments. `GC.gc`, `fix_address!`, `free_address!` and
  `objectid` of a value that can change are writes of it, and no effect outside. They make the fact "reads only" a no, so the rule of a condition
  refuses them as before, with the message "changes the memory of the run". A test can call them.
- **A no is stronger than an unknown.** A call that shows an effect makes the fact a no, also when another call of the method is unknown. The
  objects of a summary stay unknown as a whole, and "reads only" with them.
- **Two words.** `declares(!outside_effect)` says that the fact is a yes, and `declares(outside_effect)` that it is a no. They take no value,
  and a method has one of them. The local facts of a method hold what it declares.
- **A declaration counts only where the compiler gives unknown.** The summary then has the declared value and says that it comes from the
  declaration, and a caller reads it as a yes or a no. `explain --facts` shows `"from": "the declaration"`, with the cause of the unknown.
- **The rule of a declaration** is a rule that needs facts, so it is in `ASK_FUNCTION`
  ([decision 117](#117-the-answer-about-a-method-has-two-layers-the-check-of-its-body-and-the-rules-that-need-facts)). A declared
  `!outside_effect` against an effect that the compiler finds is an error at the step that is the cause. A `declares` that the compiler does not
  need gets a warning, which blocks nothing.
- **A test declares `!outside_effect` without a statement.** So a test with an effect has an error at the step that is the cause: the edit
  that gives the test its effect shows it, and the test run lists the test as blocked by its own error. With `declares(outside_effect)` the test
  runs. This statement takes the place of the call `allow_outside!` that decision 61 proposed, and the reason stands in a comment.
- **The run checks the declaration at the safety level 2.** The word `active_declaration` of the machine holds the declaration that is active:
  the slot of the method with the number of the fact, or 0. The code of a method that declares `!outside_effect`, and of a test that does not
  declare `outside_effect`, writes the word at its start, and writes the old value back at each end. A test writes a word below 0, because it can print
  ([decision 173](#173-a-print-is-an-effect-of-a-method-and-not-of-a-test)). Each call of a C function runs the code of
  its slot first. For a function without the pure declaration, this code ends the run when the word is not 0. So the run checks a declaration
  where the compiler can not: where a call selects its method when the program runs.
- **The fault is data,** as a broken condition ([decision 104](#104-a-broken-condition-is-data-until-something-shows-it)): the kind
  `FAULT_DECLARES`, the word, and the name of the C function. Each server writes the reason with the names of now, and an executable has it from
  its build: "`sum_sources(Vector{Source})` declares `!outside_effect`, and its run called the function `getppid`". For a test it is
  "the test `test_sources()` has no effect outside of the program unless it declares `outside_effect`, and its run called the function
  `getppid`".
- **The code comes from the text of the method and from the role of its name,** and not from its facts, because the facts read the calls of the
  code. So each test has this code at level 2, also a test for which the compiler finds a yes. The levels 1 and 0 have none of it: a method
  there has the code of the same method without its `declares`, and the nodes of a `declares` without code do not count for the copy limit.
- **A request declares nothing,** so an `evaluate` in an instance can call a C function. Each run starts with the word 0, because a run that a
  fault ended did not write the old value back. A traced run has two machines for each side, and the start of a traced call gives the inner
  machine the word of the outer one.
- **Stock Julia has the same check** from `add_condition_checks` of [ConditionChecks.jl](../../src/ConditionChecks.jl): a scoped value holds the
  declaration that is active, and each `ccall` of a function without the pure constant reads it.
- **Rejected:** a value of its own in the summary for the four functions that change the memory of the run, which only the rule of a condition
  reads. It is a twelfth fact in all but the name. **Rejected:** a test with an effect that the test run gives the outcome "failed", without an
  error. The test run of both servers then needs a second way to refuse a test, and the agent sees the fault only at the next test run.
  **Rejected:** code that reads the fact of its own method, so that only a method with an unknown has the check. The answer about a body then
  waits for the summary of its method, which reads the calls of each body in its cycle. **Rejected:** two functions of the machine for the start
  and the end of a method that declares. A call of the machine costs more than a load and two stores.
- **An exception:** a throw jumps over the ends of the methods that it leaves. So at the level 2 each `try` keeps the word, and its `catch` and its
  `finally` write it back ([machine-code.md](../package/compiler/machine-code.md#exceptions)).
- **A limit:** a call with a value of an open type selects its method when the program runs, also when one method fits. So the compiler gives
  unknown for each method that makes such a call, and a declaration of the called method does not help the caller. The plan
  [a call selects its method when the program runs](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) says which methods such
  a call can reach. **A second limit:** a method with keywords has no `declares` yet, as it has no condition yet. It gets the error "a
  `declares` of a method with keywords is not in the language yet".
- **Cost:** the answer about each method without an argument reads whether its name is that of a test, and each check of a program with tests
  asks the summary of each method that a test reaches. The programs of the test files had six tests that have or get an effect, and each one got
  the statement. At level 2, each test, each method that declares and each C function without the pure declaration has the code of the check.
  So a test has other code at level 2 than at the levels 1 and 0, and the first test run at another level compiles each test again.
- **Shown by:** "A declaration that a method has no effect outside of the program" in
  [CheckerTest.gl](../../test/CheckerTest.gl), "A declaration of an effect" in
  [QuestionTest.gl](../../test/QuestionTest.gl), and "a test with an effect outside of the program does not run, unless it declares
  the effect" in [NewServerTest.jl](../../test/NewServerTest.jl), where the answers of an edit are those of the server in Julia. The check of a
  run: "a run at level 2 ends when a method that declares `!outside_effect` reaches a C function" in
  [LanguageTest.jl](../../test/LanguageTest.jl), with stock Julia and with the code of the three levels, "a run at level 2 ends when a test or a
  method that declares `!outside_effect` reaches a C function" in [NewServerTest.jl](../../test/NewServerTest.jl), with both servers, a
  report, an instance and a new name, and "an executable checks a declaration `!outside_effect` at the safety level 2, with the names of its
  build" in [BuildTest.jl](../../test/BuildTest.jl). The random comparison `conditions` of
  [ConditionComparison.jl](../../test/ConditionComparison.jl) edits the declarations of a program that reaches a C function, and each test gives
  the outcome of stock Julia at level 2 and of an empty store at each level: 8 rounds end 1,180 runs at the declaration of a method and 3,866 at
  the declaration of a test, with no difference. The comparison `questions` compares the fact of methods that declare. A call of a method that
  declares takes 1.02 times the time of level 0 at level 2, by [declaration-costs.jl](../../probe/declaration-costs.jl).

## 123. A method declares what it changes, and the declaration counts where the compiler can not say

**Built in [Summary.gl](../../compiler/Summary.gl), [Checker.gl](../../compiler/Checker.gl), [Parser.gl](../../compiler/Parser.gl),
[FactsAnswer.gl](../../server/FactsAnswer.gl), [LlvmText.gl](../../compiler/LlvmText.gl), [Machine.c](../../runtime/Machine.c) and
[ConditionChecks.jl](../../src/ConditionChecks.jl)** by step 3 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **The fact, with the arguments and the
fields as its declaration and a hash at level 2: the owner, 2026-12-19. The data of a summary, the two words, the values without a name, where
a declaration counts, the two rules, and what the hash reads: a proposal.** The fact "reads only" of
[decision 105](#105-a-condition-only-reads-and-the-summary-of-a-method-says-what-the-method-can-change) has what a method can change: the objects
of its arguments, and now the fields.

```julia
function add_item!(counter::Counter, item::Int)      # the compiler finds: the field `Counter.total` of `counter`, and the parts of `counter`
    push!(counter.items, item)
    counter.total = counter.total + item
    return nothing
end

function sum_shapes(shapes::Vector{Shape}, counter::Counter)   # unknown by the compiler: `measure(shape)` selects its method
    declares(writes(counter))                                   # by the declaration: it can change `counter`, and it keeps `shapes`
    for shape in shapes
        add_item!(counter, measure(shape))
    end
    return counter.total
end

function get_size(shapes::Vector{Shape})             # a condition can call it, because it declares the two facts
    declares(!writes)
    declares(!outside_effect)
    return measure(shapes[1])
end
```

- **The fact has no second number.** A yes says that the method changes nothing. A no has the objects of the arguments that the method can
  change, those of them that a write of an array can change, and the fields that an assignment can change in these objects.
- **A field is a text,** as `Counter.total`, from the step of the assignment. The fields of a summary are in the order of their texts, so two
  ways to the same program give the same answer. A write of an array names no field: an assignment to an element, `push!`, `pop!`, and a C
  function without the pure declaration, which can change each array that it gets.
- **Two words.** `declares(!writes)` says that the method changes no object of its arguments. `declares(writes(counter, Shape.size))` names
  all that the method can change. An argument is its object with each part, and each kind of change. A field of a struct that can change is
  this field in each object that the method reaches from its arguments. A method has one of the two words, and a method that changes the
  memory of the run can have none.
- **A fact takes values without a name,** before each value with a name. A list of arguments has no name to give.
  The store keeps such a value as each other use: an argument by its place, and a struct and a field by their numbers, so a new name is in
  the text.
- **A declaration counts where the compiler can not say.** This is where the objects of the method are unknown, and where the compiler finds
  more changes than the declared ones. The second case comes from a call of a method that declares: the compiler knows what this method
  keeps, and it does not know what the changed objects hold after the call, so it lets them hold each object that the call reaches. The
  summary then has the declared changes, and says that they come from the declaration. When the objects are unknown, the result can be or
  hold each argument, which is never wrong.
- **The rule of a declaration** is in `ASK_FUNCTION`, as that of [decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement).
  A step that changes an object or a field that the declaration does not have is an error at this step, and so is a step that changes the
  memory of the run. The rule reads what the steps of the method show. A call of a method that declares changes what that method declares. A
  call about which nothing is known changes nothing for the rule, the result of each of the two is a new value, and the call puts no object
  into another one. The compiler can not say more there, and the run at level 2 checks it. A `declares` gets a warning when the compiler finds
  no more changes than the declared ones.
- **The rule of a condition has its unknown.** A condition that calls a method about which the compiler can not say that it only reads has an
  error. Before, the compiler accepted it. The method can declare `!writes` and `!outside_effect`, and then the condition can call it. A
  method that declares `writes` is an error in a condition when the call gives it an object of an argument.
- **The run at level 2 compares the content of each kept argument** at the start and at each end of a method that declares. The number of a
  content reads each value that the argument reaches, without a field that the declaration names
  ([machine-code.md](../package/compiler/machine-code.md#the-content-of-an-argument)). Two different numbers end the run, and the fault has
  the place of the argument. A second word of the machine holds the method that declares, and `GC.gc`, `fix_address!`, `free_address!` and
  `objectid` of a value that can change end the run while it is not 0. Stock Julia has the same check from `add_condition_checks`.
- **A kept argument that shares an object with a declared argument has no check.** The declaration lets the method change each object that a
  declared argument reaches at the start of the call, and such an object can also be behind a kept argument.
- **Three limits of this check.** It compares the start with the end, so a method that changes a value and gives it the old content back has no
  fault. It does not walk through a field that the declaration names, so it does not see an object that only this field reaches. And a struct
  that can not change is read one time for each place that holds it, so a large value of such structs with many shared parts is slow.
- **Cost:** the number of a content reads each kept argument two times for each call. A call with small arguments takes about 56 ns more at
  level 2, and an array of numbers about 1.2 ns for each number. A method that reads one number of an array of 1,000 numbers takes 156 times
  the time of level 0. So the limit of 2 times that the plan has for a call of a method that declares does not hold for this fact. The plan
  has a proposal of a limit for each call and for each 8 bytes of a kept argument. The levels 1 and 0 have none of this code.
- **Rejected:** a check at each write. Each assignment of the program then has more code at level 2, and the check must know which objects
  existed before the call. **Rejected:** a walk at the end that leaves out what the declared arguments reach at that time. A method that puts
  a kept object into a declared one, as `push!(result, shapes[1])`, then gets a fault that is wrong. **Rejected:** a set of the declared
  objects that the run keeps from the start to the end. A search of the memory moves the objects, so the search must then keep the set right.
- **Rejected:** a name for each value, such as `declares(writes(argument = counter))`, which says nothing more. **Rejected:** a path of an
  argument, such as `counter.total`. The computed fields are pairs of a struct and a field, and a path needs an object for each field of each
  argument. **Rejected:** a rule of a declaration that reads each object that a call can reach. The objects of a caller of a method that
  declares then hold each other, and a method with the same declaration as the method that it calls gets an error.
- **A limit:** a call with a value of an open type selects its method when the program runs, also when one method fits, so no declaration says
  what such a call changes. A condition with such a call has an error that says so, and the way out is a test with `isa` before the call.
  The block `methods f(T)` has the methods that the call can reach, so a later step can give the call the facts of these methods.
  **A second limit:** the compiler does not know the types of the objects of a summary. So it lets a changed object hold an object that its
  type can not hold, and a method that calls a method that declares gets more changes than it has. Its own `declares` says less, and counts.
  The fact about references of the plan says later what a call puts into its arguments.
- **Shown by:** "The forms of a write" and "A declaration of what a method changes"
  in [QuestionTest.gl](../../test/QuestionTest.gl), "a method declares what it changes" in
  [CheckerTest.gl](../../test/CheckerTest.gl), with each form of the two words, each error of the two rules and each warning, "explain gives
  the facts of a method, each with its cause" in [NewServerTest.jl](../../test/NewServerTest.jl), and "the `declares` of a method is a part of
  its own" in [BinderTest.jl](../../test/BinderTest.jl), with a new name of a struct and of a field. The check of the run: "a run at level 2
  ends when a method that declares what it changes writes more" in [LanguageTest.jl](../../test/LanguageTest.jl), against stock Julia and
  at the three levels, and in [NewServerTest.jl](../../test/NewServerTest.jl), with both servers, a report and an instance; "the number of a
  content reads each kind of value, and it does not depend on an address" in `LanguageTest.jl`, with each setting of the memory; and "an
  executable checks a declaration of what a method changes at the safety level 2, with the names of its build" in
  [BuildTest.jl](../../test/BuildTest.jl). The random comparison `conditions` of [ConditionComparison.jl](../../test/ConditionComparison.jl)
  edits the declarations of a method whose call changes a field of its argument or the memory of the run, or only reads, behind a call that
  selects its method: 8 rounds end 542 runs at such a declaration, with the outcome of stock Julia and of an empty store. The comparison
  `questions` compares the fields of each summary and the fact of methods that declare the two words: 8 rounds give no difference in 5,409,253
  answers. The costs are from [declaration-costs.jl](../../probe/declaration-costs.jl).

## 124. The answer of a request shows at most 10,000 bytes of the print of its value

**Built** in step 7 of [the plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md) ([Print.c](../../runtime/Print.c),
[instance.md](../package/runtime/instance.md)). **The owner, on proposals of the assistant**, on 2026-12-20: the bound, and then the cut in the
server, so that the names of decision 114 stay as they are. The print of a value stays the print of `repr` in Julia. The answer of `evaluate` shows the whole print when it has at most 10,000 bytes. A longer print shows its first 5,000 bytes, ` ⋯ n bytes ⋯ `
and its last 4,950 bytes, with whole UTF-8 characters.

- **The time:** the print counts in the processor time of the request. A print that does not end in time stops the request with `time_over`, and
  the request takes no effect.
- **The names:** the instance prints the names with the long numbers of things, as
  [decision 114](#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table) says, and the server cuts the print after it
  shows the names of now. A long number has 11 bytes and a name at least 1 byte, so the instance keeps the first and the last 55,022 bytes of
  the print. It sends them with the bytes of the whole print, and with each name of a type that the print wrote and how often it wrote it. The
  server finds the size of the whole print with names from these counts, so it looks up each name once.
- **Why:** the answer is the screen of the agent. The REPL of Julia shows the start and the end of a long text on its screen, in the same form.
  Code that reads a value gets the whole value, as in Julia. A value whose print never ends, such as a value that holds one part in 2^60 places,
  stops as Ctrl-C stops the print in the REPL.
- **Rejected:** a limit in the print itself, as `:limit` of Julia does for an array. The print would then differ from the print of `repr`. Also
  rejected: no limit. An answer of 155 MB then takes minutes, and an agent can not read it. Also rejected: the names that the agent sees in the
  instance, with each request, and with `update` or each request for the types below an open type. A kept result would then keep the names of
  its run, and each new kind of value that prints a name would need its own way into the instance.
- **Cost:** the instance reads the clock after each 4,096 values that it prints, keeps up to 110,044 bytes of a print and a count for each slot,
  and sends them to the server. The middle of a long print is not in the answer, and an agent reads it with code.
- **Shown by:** the tests "the answer shows at most 10,000 bytes of a print, and the print counts in the time of the request" and "a long print
  shows the names that the program has now" of [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl).

## 125. A copy of an instance is an instance

**Built** in step 2 of [the plan of the copy](../../plan/pending/an-agent-works-on-a-copy-of-a-live-program.md)
([InstanceRun.c](../../runtime/InstanceRun.c), [Instance.gl](../../server/Instance.gl), [instance.md](../package/runtime/instance.md#a-copy)). **The owner**,
on 2026-12-22, on proposals of the assistant. `giulia copy-instance <name> <new name>` makes a copy of an instance with all its variables. The copy has a name
of its own, and each command of an instance works on it. `giulia update <name> --branch <branch>` gives an instance the program of another branch.

- **How:** the instance makes a copy of its process with `fork`, as it does for the backup before each request. The copy takes a socket file and a control
  socket of its own, which the request made and gave to the instance. It searches its memory, and then answers the request. The instance does not wait for it.
- **Why:** a table that took 3 s to make can then serve five versions of a function, each in a process of its own. An edit that is wrong ends or changes
  only the copy. A copy costs only the pages that one of the two processes writes.
- **The life:** a copy ends with `giulia stop`, with its branch or with the server. It has no pause of one hour, because the copy can be the way back to older
  data. `giulia instances` shows its origin and its own memory.
- **The memory:** a copy is refused when the machine has less free memory than the process of the instance uses. The system ends no copy to make room, because a copy
  can hold the only values that are right.
- **Rejected:** commands of their own for a try and for a question, because they repeat `copy-instance`, `evaluate` and `stop` with all their options. Also
  rejected: the branch as an option of `copy-instance`, because the program of an instance then changes in two ways.
- **Cost:** a search moves no value out of a page that both processes have, so while a copy lives, the instance can keep pages with few values
  ([decision 97](#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)). A copy that nobody stops keeps this memory.
- **Shown by:** the tests of [InstanceTest.jl](../../test/InstanceTest.jl) with a copy, one of them with a kill at each point, and the test "five copies of an
  instance run the programs of five branches, and the instance stays as it was" of [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl).

## 126. A measure is a row of one table in git, and an exact row keeps its record

**Built** by steps 2 to 5 of [the system is as good as Julia](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md).
**That an exact run guards each land and a run of the times each day: the owner (decision 3 of the plan). The table, the kinds, the record and
the history: proposals P2, P3, P4, P7 and P11 of the plan, which the owner approved with the plan.**

- **The table:** [record.tsv](../../measure/record.tsv) has a row for each number: its name, unit, kind, limit, step, record and reason. A
  smaller value is better in each row.
- **The kinds:** an `exact` row has a count of instructions in user mode, a size in bytes or in kB, or a count. Each other row is a `time`. An
  exact run gives the counted server and each executable fixed addresses, gives each server 4 processors, and does five parts of the groups at a time.
  The instructions of a request are the median of its runs, and each counted request waits until the server is quiet, so that they contain no other work.
- **One processor for the edit of `wrap`:** the **owner** approved it on 2026-12-30. With 4, one to three compile processes got one of its three functions, and each one costs 5.9 million instructions, so one commit gave
  three values. **Limit:** the four rows `from the edit to its results` do not show a more expensive start of a compile process. The rows of the builds do.
- **The record** moves in one direction without a word: a value better than the record by more than the step must become the new record, and
  a worse one needs a reason. One land can make a row up to 2 % worse than on `main`. A larger loss, or one over a limit that holds on `main`, needs the
  word of the owner: `record --reason <text> --owner`.
- **The history** of each result is outside of git, in `~/.local/state/giulia-measures/`.
- **Each plan that states a limit** adds its measure to the table in the step that builds it.
- **Why:** a count of instructions holds under the load of the machine, so an agent can check it before each land. A record in git shows each
  move of a number in the diff of the branch.
- **Why 2 %:** the owner decided it on 2026-12-22. The questions about small losses stopped the queue of the lands, and nearly each new function of the
  compiler costs a part of a percent.
- **Rejected:** times before a land, because the load moves a time. A run of `main` beside each branch, which takes two times as long. A record
  outside of git, which a branch can not show. Three edits of 125 functions before each counted request, which bring the holder into other states: a wait for a
  quiet server gives a smaller spread and costs no processor time. The history in git, which each land changes and each merge must join.
- **Cost:** about one minute for each land on 4 cores. A record holds for one configuration: the processor and the versions of LLVM, of the C
  compiler, of the C library and of Julia. A new version is a commit of its own with the new records.
- **Shown by:** [MeasureTableTest.jl](../../test/MeasureTableTest.jl), which checks each rule with made rows, and the proof of step 5 of the
  plan: 20 exact runs of one commit, and ten changes with a known cost.

## 127. The programs of the measure run in Giulia and in stock Julia, and a round costs the difference of two runs

**Built** by step 3 of [the system is as good as Julia](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md).
**That the programs are the compiler of Giulia and about ten small ones, and that stock Julia gives the numbers: the owner (decision 2 of the
plan). The sources of the programs, the cost of a round and the rule of the target: proposals P1, P5 and P6 of the plan, which the owner
approved with the plan.**

- **The programs** are in [measure/](../../measure/). Each one does one kind of work a given number of rounds, and writes a number that
  depends on each result. The micro benchmarks of Julia, `BaseBenchmarks.jl` and `GCBenchmarks` are their models. `CompilerRounds.gl`
  compiles the source of the compiler.
- **Stock Julia runs the same files,** with the checks of the conditions, and must write the same number.
- **The cost of a round** is the cost of a run with 2R rounds, less that of a run with R rounds, divided by R. The start of a process and the
  compile in Julia drop out. **The memory of the work** is the largest memory of a run with R rounds, less that of a run with no round.
- **The target** is a processor time and a memory of the work of at most those of stock Julia. The count of instructions keeps the state
  between two runs of the times.
- **Why:** both systems do the same work, so the ratio says how far Giulia is from Julia. The difference of two runs needs no clock inside
  the program and no harness that only Julia has.
- **`Hanoi.gl` also has a version in C,** [Hanoi.c](../../measure/Hanoi.c), with the target of at most the processor time of C. **The owner, 2026-12-24,** after a comparison of
  the three languages. It guards the print of lines. C has the same buffer of 64 kB as an executable of Giulia
  ([decision 182](#182-an-executable-keeps-its-output-in-the-buffer-of-the-c-library)), so the ratio shows the code and not the size of the buffer. The lines of a counted run go to
  `/dev/null`, so the speed of a disk or of a reader does not count, and the measure does not keep 220 MB of text.
- **Rejected:** only programs of our own design; the projectured editor as a program of the measure, because the measures must not depend on
  it (decision 2 of the plan); the count of instructions as the target, because two programs with equal counts can need different times.
- **Cost:** a run of the times runs each program 15 times in each system. The programs need about 35 s in an exact run, and `Hanoi.gl` less than 1 s of it.
- **Shown by:** [MeasureProgramTest.jl](../../test/MeasureProgramTest.jl), which checks that each program writes the same lines in both
  systems and in C, and the check of each run of the times that a round from 2R to 4R costs what a round from R to 2R costs.

## 128. An address comes only from C, and `Ptr{T}` is a type as `Vector{T}` is

**Built** in step 2 of [the plan of the window](../../plan/done/a-program-opens-a-window.md) ([Type.gl](../../compiler/Type.gl),
[Reader.gl](../../compiler/Reader.gl), [Checker.gl](../../compiler/Checker.gl), [CFunction.gl](../../compiler/CFunction.gl)). **Proposals** 1 to 4 and 7 of
the plan, which the owner approved on 2026-12-22. The other points are proposals of the assistant in the work on the step.

- **The value.** An address is `C_NULL`, a result of a C function, a value in the memory of C, or another address with a number added. A program can make none
  from a number or from its own array.
- **The type.** `Ptr{T}` has the name of `T` in its text, so a rename of a struct changes no use of `Ptr{Row}`. `T` is a type of numbers, `Cvoid`, another
  address, or a plain struct: a struct that can not change and has only fields of these types and other plain structs. The checker finds this from the trees of
  the structs and not from their layouts, so a struct can hold an address of its own type.
- **The names of C**, such as `Cint`, are other names of the types of numbers. The reader puts the type into the program, so `show` prints `Int32`.
  `Ptr{Cvoid}` is `Ptr{Nothing}`, as in Julia.
- **The operations** are those of Julia: `address + n` counts bytes for each type, `==` compares two addresses of two types, and `Ptr{T}(address)` changes only
  the type. `Int(address)` gives its bits without a check. `===` of addresses of two types is always `false`, and the checker refuses it with the way around it.
- **Why only from C:** the store keeps the result of a test that reached no C function without the pure declaration. An own array has another address in each
  run. So `pointer(values)` could give such a test another result each time, and the store would keep the first one. With this rule, the record of a test
  needs no new part. A test can still make an address from `C_NULL` and a number, so a read of the memory has a mark of its own
  ([decision 147](#147-a-read-of-the-memory-of-c-is-one-instruction-and-its-function-counts-as-a-c-function)).
- **Why the names of C are only names:** Julia has one type with two names too. Each part of the compiler that compares two types then knows one of them.
- **Rejected:** `pointer(values)` and `Ptr{T}(n)`, for the reason above. Also rejected: a type `Ptr` without a target, because `unsafe_load` needs the type of the
  value. Also rejected: a mark at a struct that C knows, because the layout of a plain struct is that of C already. Also rejected: a struct by value in a call
  of C. The rules of the processor for it are long, and the editor has one such call, with a struct of 4 bytes, which is a `UInt32` for C.
- **Cost:** a C function that wants a place for a struct gets an array with one element until the program has `Ref`. The names of C hold only for Linux on an
  x86-64 processor, where `Cchar` is `Int8` and `Clong` is `Int`.
- **Shown by:** the functions `run_addresses`, `run_address_places`, `run_c_types` and `run_c_arrays` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which
  give the results of stock Julia, the test "an address comes only from C, and `===` of two types of addresses is always false" of
  [CheckerTest.gl](../../test/CheckerTest.gl), the test "a struct behind an address of C" of [BinderTest.jl](../../test/BinderTest.jl), and
  [WindowTest.jl](../../test/WindowTest.jl).

## 129. An executable reports its searches for free memory when a variable of the environment names a file

**Built in [Machine.c](../../runtime/Machine.c) and [Executable.c](../../runtime/Executable.c)** by step 4 of
[the system is as good as Julia](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md). **That the run process writes
the count of its searches and the longest one at its end, when a variable of the environment asks for it: the owner, 2026-12-22. The name of the
variable, the file and the line: a proposal.** With `GIULIA_SEARCH_REPORT=<path>`, an executable adds the line `searches 14 longest_ns 1873201` to the
file at its end ([memory.md](../package/runtime/memory.md#the-report-about-the-searches)).

- **Why:** a search stops the program, and nothing outside of the process can see it. The longest search is what a user of an editor notices.
- **Why a file, and not the error output:** the output and the error output belong to the program.
- **Why at the end, through `atexit`:** each end of a run writes the line, also a fault, and no exit code changes. A crash in C writes nothing.
- **Rejected:** a function of the language that gives the times, because each program of the measure must then ask for them. **Rejected:** a report of
  each run process of the server, because the programs of the measure are executables.
- **Cost:** without the variable, one comparison for each search. The code and its four C functions need about 1,100 bytes in each executable.
- **Shown by:** "each end of a run has its exit code and its lines" in [BuildTest.jl](../../test/BuildTest.jl), with a run that ends well, a run that
  breaks, and a file that the process can not write.

## 130. A run process that prints for the person itself keeps the names of each block of methods beside its table

**Built** in part 6.1 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **The owner** chose
on 2026-12-20 that the run of a program and an executable get the names of the called function and of its methods, so that a selection that
stops shows the names of the program. The form of the names and the seed of the server are **proposals** of the assistant.

- **The name of a block `methods f(T)`** is the text of the names that the block holds: the call and each method that can fit, with a line end
  between two. `make_methods_names` of [SelectionCode.gl](../../compiler/SelectionCode.gl) makes it from the same list as the block.
- **The block `methods refused f(T)`** is for a call for which a made tree throws a `MethodError`, as for a keyword that the method does not
  have, or for a list whose values fit no method. No run selects from it, so it has only the names of the call. The program then
  needs no code of a method that would fit, which can be a code without a result type, or a code that nothing else reaches.
- **Which run processes get them:** those that print for the person itself. These are the run of a program, an executable, and the seed of the
  server. They get the name of each block that their code reaches, after the names of the types, as the program shows it. The server shows
  the output of an instance, of a run of tests and of a traced run with `show_names`, so these get no name of a block: the block has the same
  text with the long numbers of the store.
- **A selection that stops** writes the names that the process keeps for the slot of the block, and else the names in the block. The two
  methods have the order of the block, which is that of the long numbers of the things in their slots, so it can change from store to store.
- **Why:** the block holds the long numbers of the things, so that one program gives the same code in each store (decision 81). An executable
  and the run of a program write their texts themselves, with no server that changes the long numbers into names. A test of the comparison of
  executables showed `the call ~uq8bt2p1xw(Any) fits ~uq8bt2p1xw(Any) and …` in place of `the call h1(Any) fits h1(Any) and …`.
- **Rejected:** the long numbers in the text of an executable, as a limit of the executable. A person who runs the file can not read them.
- **Cost:** each start and each update of the run of a program, and each build, computes the methods that can fit each block that the code
  reaches, again. The file of an executable has one name more for each such block.
- **Shown by:** "each end of a run has its exit code and its lines" of [BuildTest.jl](../../test/BuildTest.jl), with a call that two methods fit
  and a call that no method fits; "a selection that stops in a run names the call and its methods as the program shows them" of
  [NewServerTest.jl](../../test/NewServerTest.jl); "a selection that stops names the call and its methods as the program shows them" of
  [ProgramRunTest.jl](../../test/ProgramRunTest.jl); and the comparison `executables` of
  [run-comparisons.jl](../../test/run-comparisons.jl), whose random programs have calls with values of open types.

## 131. A call by name gives no value when a method that can fit gives none

**Built** in part 6.2 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **The owner** decided on
2026-12-22 to "keep the Giulia way": a method gives a value only with `return`, and the last statement is no value, as it is in Julia. The use of a
missing result is an error before the run for a call by name, and stops the run for a call of a value. The rule for a method that never comes back
and the form of the entries are **proposals** of the assistant.

```julia
function visit(sizes::Vector{Int}, shape::Box)
    push!(sizes, shape.size)
end
function visit(sizes::Vector{Int}, shape::Ring)
    return shape.size
end
function area(shape::Box)
    return shape.size
end
function area(shape)
    error("no area")
end
```

- **For `shape::Shape`, the use of `visit(sizes, shape)` is an error:** "visit(Vector{Int}, Shape) gives no value; a method that can fit has no `return` with
  a value". As a statement, the call is right, whichever method runs.
- **`area(shape)` gives an `Int`,** because the second method never comes back: each of its paths ends with `error`, a `throw` or a loop without an end. It
  adds nothing to the result type of the call, as in Julia. `never_comes_back` of [Selection.gl](../../compiler/Selection.gl) reads this from the tree.
  When no method that can fit comes back, the call does not either ([decision 330](#330-a-call-that-never-comes-back-can-stand-in-the-place-of-a-value)).
- **The same holds for a call that fills in a default value,** because this call selects a method again. The owner said on 2026-12-30 "Yes, it's way A", to the question whether the edit refuses the use of `pick(item)` in this program:

  ```julia
  function pick(value, size = 5)
      return "b"
  end
  function pick(value::String, size::Int)
      length(value)
  end
  ```

  The message is "pick(Any) gives no value; a method that can fit has no `return` with a value", also when the run would never select the second method. A call in a line of its own is right, also with a list, such as `pick(items...)`. A method that only throws is no method without a
  value ([decision 330](#330-a-call-that-never-comes-back-can-stand-in-the-place-of-a-value)). `find_end_result` of [Keyword.gl](../../compiler/Keyword.gl) reads the end of such a call from the method that it selects, and `drop_list_results!` of
  [ListCall.gl](../../compiler/ListCall.gl) lets a call with a list run in a line of its own. **Rejected:** a stop of the run when such a method wins. Each call with a list in a line of its own would need a second form of its code, and default values would have a rule of their own.
- **The entries of a block have one form.** When the methods that can fit do not all give the result of the call, each entry is a `boxed f(M)`, and the code
  of `select` takes the value out of its box, or drops it.
- **Why:** without the rule, the call gives `nothing` for the first method, and Julia gives the array. So the program has a wrong result and no message.
- **Rejected:** the rule of Julia, that the last statement is the value. A method that runs only for its effect would get a result by accident.
  **Rejected:** a stop when the program runs, for a call by name. The checker knows all methods, so it finds the error before the run.
- **Cost:** a Julia program needs a `return` in such a method. A new method without a `return` is an error in each function that uses the result of a call
  that it can fit. The message names no method, because the compiler knows only the long numbers, and their order changes from store to store.
- **Shown by:** "a function that gives no value" of [CheckerTest.gl](../../test/CheckerTest.gl), [CallWithoutEndTest.jl](../../test/CallWithoutEndTest.jl) for default values, `run_methods_without_value` of
  [LanguageProgram.gl](../../test/LanguageProgram.gl), and the random programs of the language, whose functions with many methods can have a method that never
  comes back.

## 132. The server changes the places of two instances in one step

**Built** in step 3 of [the plan of the copy](../../plan/pending/an-agent-works-on-a-copy-of-a-live-program.md)
([Holder.gl](../../server/Holder.gl), [Instance.gl](../../server/Instance.gl), [instance.md](../package/runtime/instance.md#a-change-of-places)). **The owner**, on
2026-12-22: the way back is a change of places. How it works is a proposal of the assistant, which the owner approved on the same day. `giulia exchange-instances <name> <copy>` gives an instance and a copy
of it the name of each other. The code of `--before` runs in the instance, and the code of `--then` in the copy.

- **How:** the names change last, after the code of both options. The server exchanges the names of the socket files, tells both processes and changes both
  rows, before it reads another message. The row is the place, with the name, the origin and the pause, and the process moves between the rows.
- **Why the server:** it deletes the socket file of a process that ended, by the name in its row. When the request changes the names of the files and then tells
  the server, an agent that leaves between these two steps lets the server delete the file of the wrong process.
- **Why the names change last:** a fault of the code or an agent that leaves then changes no name, and no name has to go back. When the names change before the code
  of `--then`, an agent that leaves in between lets the program continue without this code, such as the one that removes a letter that is already sent.
- **Why the process hears its name from the server:** a request that waited during the change reaches the wrong process. It finds this by the name in the state of
  the process. The number of the socket file can not say it, because the names can change two times while the request waits.
- **Rejected:** a command that only changes a name, because the way back needs two of them, and between them the name leads to nobody. Also rejected: a process that
  looks which socket file has its name, as the probe did it. The server can change the names after the process looked.
- **Cost:** the row of an instance that ended stays while a copy of it lives. A code of `--then` that ran stays when the agent leaves right before the change,
  in less than 1 ms.
- **Shown by:** the tests "an agent goes back to the copy from before an update, and reads the newer values from the other process" and "a fault in a change of
  places changes no name, and a copy can take the place of an instance that ended" of [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl).

## 133. The lists of an answer share its room

**Built. The limit for an edit and for `test`: the owner, on a proposal of the assistant, on 2026-12-22. How the lists share the room: a proposal.** The
entries of an answer of an edit and of `test` have at most 10,000 characters together, as those of a query
([decision 74](#74-a-query-reads-the-things-and-not-files)). In the answer of an edit that runs tests, the changes and the faults have one half, and the
tests have the other half. In a half, a list that needs less than an equal part is complete, and the others share the rest. A list that is not complete
has the number of the callers of a change, of the functions that a test used, or of the calls that waited, in place of their names. `left_out` has a number for
each list that is not complete, and `--all` gives each entry ([AnswerList.gl](../../server/AnswerList.gl)). The rule holds for `test --again` and the merges of
[decision 149](#149-a-small-merge-says-what-it-leaves-out) too. The list `changed` of `test --again` and the lists of such a merge, such as `missing`, are among
the lists that share the room.

- **Why a limit:** in a program of 1.7 MB, an edit that broke 550 tests gave an answer of 853 KB. The shell of an agent shows the first 2 KB of such an
  output. So the agent saw a few of the problems, and not how many there are.
- **Why each list has a part:** the lists have different uses. One room for all of them, in the order of the answer, would show the changes of a large edit
  and none of its errors.
- **Why numbers in place of names:** a test of a large program can use hundreds of functions. One such problem alone would fill the room, and the answer
  would name one test. Without the names, more than 100 problems fit, and `explain` or `--all` says more about one of them.
- **Rejected:** one number under `left_out`, as in a query. It would not say if an error or only a change is missing. Also rejected: a fixed room for each
  list, because most answers have one long list, and then most of the room would be empty.
- **Cost:** the server measures each entry that it writes. It writes no entry behind the first one that does not fit into the whole room, and no short entry for
  a list that fits into an equal part. So a large edit costs less than an answer with all entries: the first build of the compiler, which sets 1,100 functions
  at once, needs 1.5 % fewer instructions.
- **Shown by:** the test "an answer of an edit and of the tests has a limit" of [NewServerTest.jl](../../test/NewServerTest.jl), which compares both servers.

## 134. A small merge notes an origin for each definition

**Built** in step 2 of [the plan of the small merge](../../plan/pending/a-merge-brings-single-definitions.md) ([MergeAnswer.gl](../../server/MergeAnswer.gl),
[OriginGraph.gl](../../server/OriginGraph.gl), [program.md](../package/compiler/program.md#a-merge-of-single-definitions)). **The owner**, on 2026-12-22, on
proposals of the assistant. `giulia merge <from> <into> --only <definition>...` brings only the named definitions. The new program notes for each of
them that it was made from the program of the source. A later merge of this definition starts from there.

- **How:** the table `origins` has a column `definition`, which is 0 for all definitions. So the programs make a graph for each definition, and the
  rule of [decision 12](#12-a-merge-uses-each-last-common-program) holds in each graph. Each question about all edits of a program reads only the
  entries for all definitions.
- **Why:** without the note, the next full merge sees two changes of one definition, although one came from the other. In a model with 10,000 histories,
  28 % of the conflicts were then no question for an agent, and 5.5 % with the note.
- **The function, the struct and the group** of such a definition get the note too, when both programs have the same version of it. Otherwise a later merge can start from
  an older program for the function than for its method. It then makes a program that changes nothing, or it sees two changes when an agent gives the function another name.
- **Two methods with the same types** under two numbers belong together, because a function can not have both. One side deleted the method and wrote it again. A small merge of one of
  them compares both. With an entry for the new method alone, the target keeps the old one, and the next full merge deletes it: the function then has no such method, without a question.
  An open name can give two methods the same types only in the merge. The compiler knows these two (`double_methods` of the program), and the merge then starts again and compares both.
- **A function, a struct or a group that the source deleted** stays while the target has something in it. When the merge did not look at this other thing, the function gets no
  entry. So the merge that brings the delete of the last method deletes the function too.
- **`collect`** keeps each program from which the merge of a definition can start, and moves an entry to the nearest programs that stay. A `collect` changes no
  answer.
- **Rejected:** a command `take` that always gives the version of the source, because it deletes a change of the target without a word. Also
  rejected: a second table for these notes, because two tables then say the same thing. Also rejected: `collect` keeps the programs that an entry
  names. A merge could then start from a version that is too old.
- **Cost:** a merge looks at the graph of each definition that an entry behind one of the two branches names. One loop does this for 64 definitions at the
  same time. A small merge writes a row for each of its definitions, and for each function, struct and group that they are in.
- **Shown by:** [SmallMergeTest.jl](../../test/SmallMergeTest.jl), and the random comparison `small-merges`, where a plain model with a slow search says what
  each merge gives, and a second server collects between the commands.

## 136. An agent can run a test again although a result is there

**Built** in step 2 of [the plan of the test results](../../plan/pending/the-test-results-go-with-a-version.md) ([TestRun.gl](../../server/TestRun.gl),
[command-reference.md](../guide/command-reference.md#a-test-runs-again)). **The owner**, on 2026-12-22: "Shouldn't we allow forcing a test if the agent decides?" The form is a
proposal of the assistant: `giulia test <branch> --again [<test>...]`.

- **How:** the request reads the kept outcome of each test, runs all of them, and compares. The new result takes the place of each old one that holds in the program, in one
  transaction. A test that gives two outcomes can run other functions each time, so it can have more than one old result.
- **Why `changed` is a fault:** the same code gave two outcomes, and [decision 14](#14-a-test-result-depends-only-on-the-code) says that this can not be. The answer is then
  not good, also when each test passes now. An agent that looks only at the exit code sees it too.
- **Why the old result goes away without a new one:** a test that stops now has no kept outcome. If the old `passed` stayed, the next `giulia test` would give it again.
- **Rejected:** an option that deletes the results first. The answer could then not compare. Also rejected: `giulia test <branch> <test>` without `--again`. An agent asks for
  one test because it wants a run, and a kept result would answer it.
- **Cost:** the server in Julia does not have it, because it goes away.
- **Shown by:** the test "a test runs again with --again, and the answer names each kept outcome that is not the new one" of
  [NewServerTest.jl](../../test/NewServerTest.jl), and the random comparison `again` of [AgainComparison.jl](../../test/AgainComparison.jl).

## 137. A process of a holder can end at each place

**Built in [server/Holder.gl](../../server/Holder.gl), [server/Server.gl](../../server/Server.gl) and [runtime/Client.c](../../runtime/Client.c). A proposal of the
assistant from 2026-12-22.** The system can end a process with `SIGKILL` between two of its calls, for example when the machine has no memory. What a process
gives to others goes through the system, so an end before each system call shows each state that an end can leave.

- **A fault after a zero byte.** The server can not know how much of an answer a process sent before its end. So it sends a zero byte and then the fault as a
  whole answer, and the command `giulia` takes what follows the zero byte. A comment of a program can have a zero byte too, so the command looks for one with
  the start of the error after it.
- **An answer ends with a line end.** The server never waits for an agent, so it can not give the fault to an agent that takes no bytes. The command then
  finds no line end, prints nothing of the part, and ends with the exit code 100.
- **The mark before the copy.** The server and the process of a request share a file in memory for the reason of a fault. A holder writes a line end into it before
  it makes the copy for a request, and it sends the number of the copy after it. When the holder ends without this message, the server answers the request in a copy of its own only when the file is empty.
- **Why no second try after the mark:** the copy can live without its holder, and nobody knows its number. A second try would do an edit two times. The agent
  gets the fault, as for each other end of a process, and looks with `show` whether the store has the edit.
- **What stays:** a copy without a holder ends its work without a watch, so the server does not end it when its agent leaves. After its end the system keeps its number until the
  server ends, because the server does not know that it must ask for it.
- **A fault of the server itself ends the request too.** The server can fail at a step of its own work: the system gives it no process, or it has too many open files. Between two events, `epoll` names
  each file of a request. While the server works at one event, `UnwatchedWork` names those that no event names. A fault ends this work: the new process, the files, and the connection, whose agent
  gets the reason. Without it, the connection would stay open and its agent would wait without an end.
- **The error output of the server decides about no answer.** It can be a pipe that nobody reads, or that its reader closed. So the server ends the connection of an agent before it writes the fault of
  a request there. And `write_log` in [Process.c](../../runtime/Process.c) writes only what the output takes at once, and leaves the rest out.
- **One spare file.** A server whose numbers of files are all in use can not take a connection. It then closes a file that it has only for this, takes the connection, and says that it has too many open files.
  Else the agent would wait as long as the programs of the other agents run.
- **Rejected:** a time after which the server ends each request. A request can run tests for a long time, and the server sees each end of a process without a time.
- **Rejected:** a pipe through which the holder lets the copy start: each edit would wait for one more change of the process. Also rejected: a message
  before the copy. It wakes the server one more time, and a rename then took 1.5 % more instructions. Also rejected: an answer in a file in memory
  that the process and the server share, with its offset as the count of the bytes that went out: each request would pay for a second file.
- **Cost:** one more call of the system for each request that is no read, and one byte for a fault.
- **Shown by:** the kind `kills` of [run-comparisons.jl](../../test/run-comparisons.jl), and two cases of it in [HolderTest.jl](../../test/HolderTest.jl): a process of a
  holder gets `SIGKILL` before each of its system calls in eleven cases, alone or at the same time as the process that made it or that it made. The same test file has a server that closes a connection early.
  [RequestEndTest.jl](../../test/RequestEndTest.jl) has a server without a process, without a free file, and with an error output that is closed or full.

## 138. A method declares that it ends with a measure, and a condition calls only methods that end

**Built in [Summary.gl](../../compiler/Summary.gl), [Checker.gl](../../compiler/Checker.gl), [LlvmText.gl](../../compiler/LlvmText.gl) and
[Machine.c](../../runtime/Machine.c)** by step 4 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **That a condition calls only methods that
end, and that an agent can declare the fact: the owner, 2026-12-19. That a call that selects its method when the program runs stays unknown
for now, and that a `while` gets a measure of its own later: the owner, 2026-12-22. The rest is a proposal.** The fact `ends` says that each
call of a method ends. A fault ends a call too.

```julia
function count_nodes(node::Node)           # in a cycle of calls: it calls itself
    declares(ends(measure = node.depth))   # the measure is at least 0, and smaller at each call inside of a call
    count = 1
    for child in node.children             # a `for` over an array that its body does not change: it ends
        count = count + count_nodes(child)
    end
    return count
end
```

- **The fact is a yes or an unknown.** The compiler finds no method that never ends, so it gives no no. The fact is unknown for a method with a
  `while`, with a `for` over an array that its body can change, with a C function without the pure declaration, in a cycle of calls, and for each
  method that calls such a method. A `for` over a range ends.
- **Two arrays from outside of a method can be one array.** So `add_all!(target, items)`, which pushes each element of `items` into `target`, is
  unknown, because a caller can give one array two times. An array that the method made is no array from outside.
- **A measure is for a cycle of calls.** It is an expression of the arguments that gives an `Int`. It only reads, it ends, and it calls no method of
  the cycle. When the methods with a measure cut each cycle of calls among the methods of the cycle, each of them ends "by the declaration". So one
  measure is enough for two methods that call each other. A measure counts for nothing else: the run can not check a `while` or a call of another
  method with it.
- **The rule of a condition:** a `requires`, a `provides` and a measure call only methods whose fact is a yes. The error names the method, and
  `explain --facts` gives the cause. A call of a condition is a call of the method, so a cycle of calls through a `requires` is a cycle.
- **The run checks the measure at the safety level 2.** At the start of a method with a measure, the measure is at least 0, and it is smaller than
  the measure of the nearest call of the same method that did not end yet. So the calls of one method inside each other have a limit, and the
  run ends. The fault is data, as in [decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement):
  "`count_up(Int, Int)` declares `ends`, and its measure is not smaller than the measure of the call of `count_up(Int, Int)` that it runs in". A
  `catch` takes no broken declaration, so the run ends there.
- **The records of the measures** are in the frames of the calls, and the machine has 64 words with the newest record of each group of methods
  ([machine-code.md](../package/compiler/machine-code.md#the-measure-of-a-method)). With one word, a method that runs inside of 1 to 1,000 calls of
  another method with a measure made its program 120 times slower, and with 64 words 1.4 times.
- **An exception takes the records of the calls that it leaves away,** that of a `throw`, that of a fault and that of a full stack. Each record below the
  stack pointer of the handler goes. A `try` has no work for the measures. **Rejected:** each handler keeps the 64 words, which makes each `try`
  pay for a check that few methods have.
- **Stock Julia has the same check:** a scoped value holds the measure of the nearest call of each method, and an exception restores it.
- **Rejected:** a measure that is smaller than the measure of the calling method. The code of a call then depends on the cycle of its target, and
  a call that selects its method when the program runs has no check. **Rejected:** a measure for each method of a cycle. The largest cycle of the
  compiler has 278 methods. **Rejected:** a condition that can call a method that is not known to end, with a limit of the time. The outcome then
  depends on the load of the machine.
- **A limit:** the measure of a method says nothing about a `while` in it. A `while` takes a measure of its own
  ([decision 139](#139-a-while-has-a-measure-of-its-own-at-the-start-of-its-body)). **A second limit:** the fact of a call that selects its method when the program
  runs is unknown, so a condition calls no method with such a call. **A third limit:** the compiler knows an array by the
  step that made it. So a `for` is unknown when its body changes another array of the same step, and when both arrays come from outside of the method.
- **Cost:** of the 1,334 methods of the compiler, 389 are known to end. The rule refuses none of the conditions of the compiler and of the
  server. The facts of all methods of the compiler take 0.52 times the time of one check of the program. A call of a small method with a measure
  takes about 1 ns more at the level 2: 1.4 to 2.6 times the time of the level 0 in three programs, by
  [declaration-costs.jl](../../probe/declaration-costs.jl). The levels 1 and 0 have none of this code.
- **Shown by:** "a method ends when each of its loops has a last pass and each method that it calls ends" and "the measures of a cycle of calls make
  its methods end, and a call of a condition is a call of the method" in [QuestionTest.gl](../../test/QuestionTest.gl); "a method declares that it
  ends, with a measure for its cycle of calls" in [CheckerTest.gl](../../test/CheckerTest.gl), with each error and each warning; "a run at level 2 ends
  when the measure of a method or of a loop is not smaller, or below 0" in [NewServerTest.jl](../../test/NewServerTest.jl), with both servers, a report and
  an instance; "the measures of more methods than the machine has groups stay apart", "a full stack leaves each method, also one that declares that it throws
  nothing", and "a throw ends the calls that it leaves, also for the measures of their methods", which stock Julia runs too, in
  [LanguageTest.jl](../../test/LanguageTest.jl); and "an executable checks the measures and the depth of a method, and the measure of a loop, at the safety level 2, with the names of its build" in [BuildTest.jl](../../test/BuildTest.jl). The random comparison `conditions` of
  [ConditionComparison.jl](../../test/ConditionComparison.jl) edits the measure of a cycle of calls, with right and with wrong measures: 8 rounds end 1,416
  runs at a measure, with the outcome of stock Julia and of an empty store. The comparison `questions` compares the fact for random cycles, loops and measures:
  8 rounds give no difference in 6,468,806 answers.

## 139. A `while` has a measure of its own, at the start of its body

**Built in [Summary.gl](../../compiler/Summary.gl), [Checker.gl](../../compiler/Checker.gl) and [LlvmText.gl](../../compiler/LlvmText.gl)** by
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md), as a part after its step 4. **That a `while` can have a
measure of its own: the owner, 2026-12-22, "yes, allow the loop measure". The rest is a proposal.** The compiler can not say that a `while` has a
last pass. The measure says why it has one:

```julia
function search(values::Vector{Int}, value::Int)
    low = 1
    high = length(values)
    while low < high
        declares(ends(measure = high - low))   # at the start of each pass: at least 0, and smaller than at the pass before
        middle = div(low + high, 2)
        if values[middle] < value
            low = middle + 1
        else
            high = middle
        end
    end
    return low
end
```

- **The text** is the statement of [decision 138](#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end), as the first
  statement of the body. It names only `ends`. The measure reads the variables, which a measure of the method can not do. A `for` takes none.
- **It is a part of the content of the method,** because a loop is no thing of its own in the store. So a merge of the content merges the loop with
  its measure. **Rejected:** a `declares` of the method that names the loop. A loop has no name, and its place changes with an edit of the body.
- **The fact:** the method ends "by the declaration", as far as this loop goes, and a caller of the method ends too. So a condition can call the method. A
  method with two loops needs two measures.
- **The measure follows the rule of a condition.** It can call a method of the cycle of calls of its method, which the measure of a method can not: the
  run computes it inside of a call of the method, whose own measure the run compared already. Such a call counts as a call of the method.
- **The run checks the measure at the safety level 2** at the start of each pass, after the condition. The limit of the next measure is a number in the
  frame ([machine-code.md](../package/compiler/machine-code.md#the-measure-of-a-loop)), so the machine has no part in it. The reason has the text of the measure, because
  a method can have more than one loop: "`search(Vector{Int}, Int)` declares `ends` for a `while`, and its measure `high + low` is not smaller than at the pass
  before". The levels 1 and 0 have none of this code.
- **Stock Julia has the same check,** made from the text of the loop.
- **A `while` in a closure takes a measure too.** The closure is in the text of its method. So the check of the method gives the errors of the measure, and the reason of a run
  names the method: "`count_passes(Int)` declares `ends` for a `while`, …".
- **A limit:** a request has no facts and no slot that a fault can name, so its run does not check the measure of a loop in its own text, also in a closure of it.
- **Shown by:** "the measure of a `while` makes it end, and a call in it is a call of the method" in [QuestionTest.jl](../../test/QuestionTest.jl); "a `while` declares
  that it ends, with a measure that reads the variables" in [CheckerTest.gl](../../test/CheckerTest.gl); "a run at level 2 ends when the measure of a method or of a loop
  is not smaller, or below 0" in [NewServerTest.jl](../../test/NewServerTest.jl), with both servers, two loops in one method, a loop in a call inside of a call, and
  an exception that leaves a loop; and "an executable checks the measures and the depth of a method, and the measure of a loop, at the safety level 2, with the names of its build" in
  [BuildTest.jl](../../test/BuildTest.jl). The comparisons `questions` and `conditions` have loops with right and with wrong measures.

## 140. A method declares that it gives the same result each time, and the run ends at the first step that can give another one

**Built in [Summary.gl](../../compiler/Summary.gl), [Checker.gl](../../compiler/Checker.gl) and [FactsAnswer.gl](../../server/FactsAnswer.gl), and
the check of a run in [LlvmText.gl](../../compiler/LlvmText.gl) and [Machine.c](../../runtime/Machine.c)** by step 5 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **The fact, that an agent can declare it, and
that level 2 ends the run at the first use of another result, and not with a second call: the owner, 2026-12-19 and 2026-12-22. The word, and that it says
something about two facts: a proposal.** The fact is a yes when the result of the method, and what it changes in its arguments, depend only on the values
of the arguments.

```julia
function get_key(shape::Shape)                       # unknown by the compiler: the call selects its method when the program runs
    declares(same_result)                            # yes by the declaration
    return compute_key(shape)
end

function compute_key(box::Box)                       # no: the number of a value that can change comes from the run
    return objectid(box)
end
```

- **Three steps make the fact a no:** a C function without the pure declaration of [decision 9](#9-a-library-is-a-definition), `objectid` of a value that
  can change, which gives the next number of the run at the first ask ([decision 98](#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)),
  and a read of the value of a `WeakRef`, which a search for free memory can make empty at each moment.
  `GC.gc`, `fix_address!` and `free_address!` give no value, so they make no other result.
- **This fact is stronger than "no effect outside of the program"** of
  [decision 122](#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement): a yes here is a yes there,
  and a no there is a no here. So `same_result` says a yes about both facts, and `outside_effect` says a no about both. The two words in one method are an
  error. The comparison `questions` checks this order for each function.
- **A declaration counts only where the compiler can not say,** as in decision 122: a computed no against `same_result` is an error at the step that is the
  cause, and a computed yes gives a warning.
- **The run checks the declaration at the safety level 2** with the word `active_declaration` of the machine, which has the number of the fact. A C function
  without the pure declaration ends the run while a declaration of one of the two facts is active. `objectid` of a value that can change and a read of the
  value of a `WeakRef` end it while `same_result` is active. The reason names the read as Julia does, `getproperty(WeakRef, :value)`. A method that declares only `!outside_effect` keeps the word of an active `same_result`, so one word is enough for both facts.
  The reason is "`get_key(Shape)` declares `same_result`, and its run called the function `objectid`".
- **Rejected: a second call.** The run calls the method again with copies of the arguments, and compares both results. This misses a function that gives the
  same value two times in one run, such as `getppid`. It doubles the time for each declared method in a chain of calls, and it needs a copy and a comparison
  of each value with all that it holds. **What the check gives up:** the run also ends when the result does not depend on the value of the step. The compiler
  gives such a method a no in the same way.
- **A limit:** the fact says nothing about a full stack. A method that takes a `StackOverflowError` with a `catch` can give another result when more calls
  wait below it, and its fact is still a yes. Else each method with a `try` around a call would be a no.
- **A test declares nothing about this fact without a statement.** Each run of a test starts with the same memory, so `objectid` gives it the same numbers.
- **The store does not use the fact for a kept result:** the record of the run decides that
  ([decision 62](#62-a-file-that-a-test-reads-is-an-input-of-its-result)).
- **Shown by:** "a method declares that it gives the same result each time" in [CheckerTest.gl](../../test/CheckerTest.gl), "a method gives the same result
  each time unless it reaches a C function or the number of a value that can change" in [QuestionTest.jl](../../test/QuestionTest.jl), "a run at level 2 ends
  when a method that declares `same_result` reaches a C function or the number of a value that can change" in [LanguageTest.jl](../../test/LanguageTest.jl),
  with stock Julia, and the tests of decision 122 in [NewServerTest.jl](../../test/NewServerTest.jl) and [BuildTest.jl](../../test/BuildTest.jl).

## 141. The result of a test holds on each kind of processor, but not when C gets or gives a float

**Built** in step 3 of [the plan of the test results](../../plan/pending/the-test-results-go-with-a-version.md) ([TestRun.gl](../../server/TestRun.gl),
[Code.gl](../../server/Code.gl), [CFunction.gl](../../compiler/CFunction.gl), [compile.sh](../../runtime/compile.sh)). The owner approved the rule with the plan on 2026-12-22. The
form is a proposal of the assistant.

- **The key of a result** starts with the maker of the code: the version of LLVM, the version of the run process, and the hash of the code that makes a block. The key of a block
  starts with the machine: the maker and the processor. So a store that moves to another computer compiles for its processor and keeps its results.
- **The exception:** a test that ran a function which gives C a float, or takes one from it, has the machine in its key. A C library selects the code of `exp` or `sin` by
  the processor, and the last digit can differ. The rule also finds an address of a float, and a struct with a float in a field, at each depth.
- **How the server knows it:** the slot of a C function has no signature, because each `ccall` has its own. So the compiler writes the line `; C gets or gives a float` before such a
  call into the text for LLVM, and the server searches the texts of the functions that ran. A function that holds a copy of a small one has the line of its call too. The server searches
  only when the test ran a C function.
- **The version of the run process** is the hash of the files in `runtime/` and of the options that the person gives to `compile.sh`. The script computes it, so two C compilers give
  one version.
- **Rejected:** the processor in the key of each test that ran a C function. It needs no line in the text. But then a test with `strlen` runs again on each new kind of processor.
  Also rejected: the hash of the file `giulia` as its version, because two C compilers give two files.
- **What it does not find:** C can write a float through an address with another type, such as `Ptr{UInt8}`, or behind an address in the memory of C. The program declares that the function is pure, and
  the person or agent who writes this answers for it. The bits of a `NaN` can also differ ([decision 58](#58-a-float-has-the-bits-that-it-has-in-julia)).
- **Cost:** the first request after this change runs each test one time, because no old result has the new key.
- **Shown by:** "on another processor, only the tests that give C a float or take one run again" in [NewServerTest.jl](../../test/NewServerTest.jl), the line that says that C gets or
  gives a float in [CodeTextTest.gl](../../test/CodeTextTest.gl), and "two C compilers give one version, and a change of a source gives another one" in
  [TestRunTest.jl](../../test/TestRunTest.jl).

## 142. The call of a value finds its code in the description of the type of the value

**Built** in part 2 of step 3 of the plan
[a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). **A proposal** of the assistant. That a
used result needs a `return` is the decision of **the owner** of [decision 131](#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none), and **the owner** added
`value::Type` to the step on 2026-12-22.

```julia
struct Cell
    compute::Function
end
function read(cell::Cell, item::Int)
    return cell.compute(item)::Int
end
```

- **Each value of an open type has the number of its type before it.** The description of the type has a list of calls: for each number of arguments, the slot of
  an entry `called …`, which gets each argument as a pointer. The code of `read` is the same for each function in the field.
- **A direct call when the compiler knows the function:** `add = x -> x + 1` and then `add(2)` calls the code of the closure, and a small closure is copied into its caller.
- **The result has the type `Any`,** and `value::Type` makes it exact again. A value of another type throws the `TypeError` of Julia.
- **A call without keywords** gives each keyword of the method its default value, or the method throws an `UndefKeywordError`
  ([decision 144](#144-a-call-with-keywords-selects-its-method-when-the-program-runs)). A call with keywords has an entry of its own
  ([decision 287](#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names)).
- **A function without a value** gives its caller the address 0. The caller stops the run only when it uses the result. No `catch` takes this stop, because no program of Julia has it.
- **Why:** a new closure adds one description and changes no list, so an edit of one function compiles nothing in the functions that call values.
- **Rejected:** the table of the selections, with one row for each type of a closure. [closure-costs.c](../../probe/closure-costs.c) shows the same time for a call, 2.5 ns against
  2.6 ns for one closure and 15.3 ns against 15.4 ns for 400 closures, and each new closure then changes the list of the methods.
  **Rejected:** a slot of the caller for each type of a closure that it gets, as Julia makes them. One function then has more than one code.
- **Cost:** a call of one of 2 closures in an array needs 8.4 ns, and 6.4 ns in Julia. A function as a value reaches all its methods, so all of them compile before a test that uses it runs.
- **Shown by:** [ClosureTest.jl](../../test/ClosureTest.jl), and the three tests about closures of [CheckerTest.gl](../../test/CheckerTest.gl).

## 143. An operation is a call of a function, and a program writes methods of it for its structs

**Built** in step 2 of [the plan of the operations](../../plan/pending/an-operation-is-a-call-of-a-function.md) ([LanguageMethod.gl](../../compiler/LanguageMethod.gl),
[Reader.gl](../../compiler/Reader.gl), [Checker.gl](../../compiler/Checker.gl), [Thing.gl](../../compiler/Thing.gl), [Edit.gl](../../compiler/Edit.gl)). **The owner**, on
2026-12-22: brackets on a struct call `getindex` and `setindex!`, and the operations of the language are functions with methods. The owner approved the rules P1 and P3 of the
plan with it. The other points are proposals of the assistant in the work on the step. [language.md](../package/compiler/language.md#the-own-methods-of-an-operation) has the forms.

- **A call whose values have only types of the language** has the instructions that it had before. The rule P1 makes this sure: an own method takes at one place or more only
  structs and abstract types of the program. The compiler asks no question for such a call, so no answer, no code and no record of a test gets a new part.
- **A call with a value of a struct** selects from the own methods. When none fits, it takes the method of the language: `a === b` for `==`, and the fallbacks of Julia for the other
  comparisons. Such a method has a tree and a made slot, such as `language !=(Color, Color)`. So the first own `==` compiles the callers of `!=` again, as each new method that wins does.
- **A struct below an abstract type of the language,** such as `Money <: Number`, gets the method of the language only where the one of Julia does the same. Julia has methods for two values below `Number`, `Real`,
  `AbstractString` and `AbstractChar`, and most of them stop for a struct. The checker refuses such a comparison, and an own method where Julia finds no winner. **Rejected:** the fault of Julia when the program runs. The
  types are known before, so an agent gets the error at the edit.
- **The function belongs to the language, and its methods to the program.** The thing of `length` has its name as its number, and it is in no store. A method names it as its owner. So
  `rename` and `move` of `length` have nothing to change, and two branches that add methods of it have no conflict.
- **A name such as `length` in a command** means the own methods of the program, because the function has no definition that a command could show.
- **In git**, the line of such a method in the file `numbers` starts with the name of the function: `==(12, 12) v5t8q1x4zn`. A small number for `length` would be a number that
  no thing of the program has, and another one in each store.
- **The callers** of an own method come from the answers of the checker, also through made slots, because a content has only the operator `+`. For the same reason, `uses` of
  `==(Color, Color)` finds `a != b`.
- **Rejected:** a method with an argument `Any`, as in Julia. One edit could then change what `values[1]` means in the whole program. **Rejected:** a call `getindex(values, 1)` by its
  name. One form for one meaning keeps the text of a program equal to its tree, and the editor has only one such call. **Rejected:** `Base.:==` without parentheses, which Julia does not read.
- **Cost:** an operation whose values have an open type stays an error until step 5 of the plan, also when the struct has an own method for it. `a ^ -1` is an error for a struct, because Julia calls `inv` there.
- **Shown by:** the functions `run_own_operators`, `run_equal_fallbacks` and `run_order_fallbacks` of [LanguageProgram.gl](../../test/LanguageProgram.gl), which give the results of stock Julia; the random programs of
  [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl) and [RandomOperation.jl](../../test/RandomOperation.jl); the tests of the rules in [CheckerTest.gl](../../test/CheckerTest.gl) and
  [ReaderTest.jl](../../test/ReaderTest.jl); [OperationServerTest.jl](../../test/OperationServerTest.jl) for the edits, the counts and the commands in both servers; [LoadTest.jl](../../test/LoadTest.jl) and
  [MergeTest.jl](../../test/MergeTest.jl) for git and two branches. The plan has the comparison of the machine code of 18,793 functions with that of the compiler before this decision.

## 144. A call with keywords selects its method when the program runs

**Built in [Keyword.gl](../../compiler/Keyword.gl), [Selection.gl](../../compiler/Selection.gl) and [SelectionCode.gl](../../compiler/SelectionCode.gl)** by step 3 of
[an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md). **The owner, 2026-12-22:** a call with keywords selects its
method when the program runs. When some of the methods that can fit do not have the keyword, the run stops with a `MethodError` for their values, as in
Julia. When none of them has it, the edit is refused. The rest is **a proposal** of the assistant.

- **The slots** are those of [decision 106](#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs), with the keywords of the call: `area(shape; scale = 2)` calls
  `select area(Shape; scale::Int)`. Its block `methods area(Shape; scale::Int)` has an entry `open area(Box; scale::Int)` for each method that can fit.
  Behind the entry stands the small code of this method for exactly these keywords.
- **The small code does what the call of Julia does, in the same order.** It goes over the keywords of the definition. A keyword that the call gives with a
  value of a type that does not fit throws a `TypeError`. A keyword that the call does not give gets its default value, or throws an `UndefKeywordError`. A
  keyword that the method does not have throws a `MethodError` after them. So the default values before the exception have their effects, as in Julia.
- **Only the methods that have a keyword take part** in the selection of a call with keywords, when one of them fits. The owner approved this rule on
  2026-12-22, in place of a `MethodError` for each method without the keyword. Stock Julia does the same: it gives each
  such method a second method for the calls with keywords, and the call selects among these. So `wide(:name; size = 2)` runs `wide(value; size)` also when
  `wide(::Symbol)` has no keyword. Without this rule, an accepted program gives another result than Julia.
- **The result type** is the join of the result types of the methods that can fit. A method that always throws for the keywords adds nothing, because the compiler
  knows it from the keywords of the call and the definition. When all of them always throw, the call gets their errors, with a `; ` between two.
- **A value of an open type for a keyword** keeps its type in the slot, as `area(Box; scale::Any)`, when it can fit and does not always fit. The small code
  of the slot has the test. A type that always fits becomes the declared type, so two calls with other types share one small code.
- **A method of default values** calls the function again with all values and the keywords, and this call selects its method again. So the method
  with all values can throw where the method of the default values has the keyword. The call gets the error of the second call then. A definition without a keyword
  takes no call with one, so its method of default values gives the error at once, also when the second call could select a method that has the keyword. Stock Julia throws a `MethodError` there.
- **An own method of a function of the language** follows the same rules ([decision 143](#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)). No method
  of the language has a keyword, so `length(shape; deep = true)` with `shape::Shape` selects among the own methods of `length`. The same call without a keyword needs an exact type until step 5 of the plan.
- **`TypeError`** is a type of the language with the fields of Julia. A program can not read `expected` and `got` yet, because Julia gives two tuples there for
  an `invoke`.
- **A tuple.** A call selects by the types in a tuple which only the run knows, as each other call
  ([decision 323](#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows)). Only the methods that take part count for this. A keyword selects nothing, so its value can be each tuple,
  and the small code tests the parts.
- **Rejected:** only a function with one method takes such a call. A second method then breaks callers that worked before.
- **Rejected:** the names of the keywords as arguments of `select`, and a search for each name when the program runs. The compiler knows the names of each call.
- **Cost:** a small code and an entry for each method that can fit, for each set of keywords and types that a call has.
- **Shown by:** the functions after `run_keyword_selection` of [LanguageProgram.gl](../../test/LanguageProgram.gl), whose results in stock Julia are in [LanguageTest.gl](../../test/LanguageTest.gl),
  also the order of the default values and each exception, the test "a call with keywords can select its method when the program runs" of
  [CheckerTest.gl](../../test/CheckerTest.gl), and the random programs of [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl), whose functions and families have
  keywords of open types and get values that do not fit.

## 145. `invoke` calls the method that the written types select

**Built in [Checker.gl](../../compiler/Checker.gl) and [LlvmText.gl](../../compiler/LlvmText.gl)** by step 3 of
[an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md). **The owner, 2026-12-22:** the language has
`invoke` as in Julia. The rest is **a proposal** of the assistant.

- **The form** is `invoke(f, Tuple{T1, ..., Tn}, values...; keywords...)`, with the function and the types of
  [`hasmethod`](#111-hasmethod-asks-the-selection-of-the-compiler-or-the-run-process-with-the-block-has-ft). The reader makes one node with two parts from it: the call
  `f(values...)` and the `Tuple`.
- **The types select, and not the values.** For written types, and for `typeof(x)` of a value of an exact type, the compiler selects as for a call with these
  types. The call is then direct, its result type is that of this one method, and a new method that wins for these types compiles the caller again.
- **With `typeof(x)` of a value of an open type,** the run process selects. The call goes to a slot such as `select f(Shape, ::Any)`. A `::` before an open type
  says that this type selects itself: the code of the slot gives the run process the type `Any`, and not the type of the value. At this place only a
  method fits that accepts each value of the type.
- **A limit:** a value that is a type and a `Val` select in the run by the value itself ([decision 228](#228-all-values-of-val-have-one-type-with-8-bytes-and-these-bytes-are-the-key-of-the-selection)).
  So the checker refuses an `invoke` with `Val` itself, or with `typeof(x)` of a value that can be a type, when only the run can select and a method has a `Val{…}` or a `Type{…}`.
- **Why the sign:** the methods that can fit are then exactly those that Julia can select. Without it, a method `f(::Shape, ::Int)` that calls
  `invoke(f, Tuple{typeof(shape), Any}, shape, number)` calls itself for the compiler. It then needs a written result type, and the result type has the types of
  methods that the call never runs.
- **Each value must have its type.** The compiler refuses an exact type that never fits. The code tests each other value after it computed all values, as Julia does, and
  throws a `TypeError` with the `func` of Julia. Its `expected` and `got` hold the first type and value that do not fit, where Julia has the tuples of
  all types and all values, so a program can not read them.
- **A written tuple type** such as `Tuple{Any,Int}` selects itself, as a written `Any` does. A tuple as the value of `typeof(x)` follows
  [decision 151](#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts).
- **A type parameter gets its type from the value,** as in Julia (the owner, 2026-12-30). An exact written type is the type of each value that passes the test, so the compiler knows the type parameter of
  `invoke(f, Tuple{Int}, value)`, and the call is direct. For another written type, as in `invoke(f, Tuple{Any}, (value, 2))`, only the run knows it. Such a call goes to the slot `select f(::Any)`, and
  takes the general code of the method. The way to the type parameters is a proposal of the assistant:
  - *The compiler knows each written type:* it finds the method itself (`find_known_method`). The block of the call has only this method, so the types of the values select it and give its type parameters.
  - *A type `typeof(x)` that only the run knows is beside a written type:* the call gives the run process the written types, and behind them the types of the values. `WRITTEN_MARK` in the block says so.
    The first half selects the method, and the second half gives its type parameters.
  - *Rejected:* two halves for each such call. A written type such as `Box` or `Tuple{Any,Any}` is no type of a value, so it does not fit `f(box::Box{T}) where {T}` in the comparison of the run process.
- **A keyword** selects nothing, and goes to the method that the types select, as [decision 144](#144-a-call-with-keywords-selects-its-method-when-the-program-runs) says.
- **Rejected:** the last argument types of `select` in memory, as for `hasmethod`. The slot of a call has the values already, so a second way for the types gives
  nothing more.
- **Cost:** an `invoke` with written types costs what a direct call costs, and a test for each value of an open type whose type can be another one.
- **Limits:** the value at the place of `typeof(x)` is `x` itself when `x` has an open type, because the slot reads the type from the value. Beside it, a union has no place,
  as for a `hasmethod`. An `invoke` of a struct with the default constructor and of a function of the language is refused.
- **Shown by:** the functions after `run_invoke` of [LanguageProgram.gl](../../test/LanguageProgram.gl), whose results in stock Julia are in [LanguageTest.gl](../../test/LanguageTest.gl), also the order of the values and
  each exception, the test "invoke calls the method that the written types select" of [CheckerTest.gl](../../test/CheckerTest.gl), the test "a new method runs again only the tests whose
  invoke it changes" of [ServerTest.jl](../../test/ServerTest.jl) and of [NewServerTest.jl](../../test/NewServerTest.jl), and the random programs of
  [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl), whose calls of families have both forms.

## 146. GitHub does the heavy work of the tests

**Built** in steps 2 to 5 of [the plan of the short tests](../../plan/done/the-tests-stay-short-and-github-does-the-heavy-work.md), and the run
of the night in its step 6. The land on GitHub is **built** in [its plan](../../plan/done/the-tests-of-a-land-run-on-github.md). **The owner**, on
2026-12-20, 2026-12-22 and 2026-12-23: GitHub runs the tests of each land and the heavy random work each night, and GitHub refuses a commit on `main` without a green run. The limits of the
test files are in [decision 211](#211-a-test-file-has-a-limit-and-the-sum-of-all-files-has-none). **Proposals of the assistant**, approved with the plans: the rest.

- **Why:** each plan adds tests, and no single test is the cause when all of them are slow. On 2026-12-20, the test jobs of all sessions took 442
  minutes, and 326 of them were random comparisons and runs with faults.
- **Twenty-one test files run only on GitHub,** because they cost much and most of them test a part that few branches change: `CloneTest`, `KeptAnswerTest`, `ProofTest`,
  `CollectTest`, `ManyAgentsTest`, `InstanceComparisonTest`, `ReaderComparisonTest`, `TestProgramTest`, `CheckedProgramTest`,
  `FaultsTest`, `LanguageProgramTest`, `BuildTest`, `ProfileTest`, `ReaderProgramTest`, `KeptBoundTest`, and six of the seven files with the tests of the server in Giulia: `ServerEditProgramTest`,
  `ServerGitProgramTest`, `ServerSaveProgramTest`, `ServerStoreProgramTest`, `ServerInstanceProgramTest` and `ServerExecutableProgramTest`. **The owner**, on
  2026-12-23, for the first ten, on 2026-12-24 for the next four, and on 2026-12-30 for the six. `ReaderProgramTest` has a part of the tests of `TestProgramTest`, and `KeptBoundTest` has
  a part of the rounds of `KeptAnswerTest`.
- **GitHub tests the merge of each land, and `main` moves to exactly this commit.** A branch waits as a temporary branch `queue/<number>-<name>`, and nothing else holds the state of
  the queue. A branch `queue/test-<name>` gets the same run and is no entry, because each command moves `main` over all green entries, and nobody approved its land. A red branch leaves it, and the ones behind it enter again without it. `main` takes no other push, also none of the owner.
- **The exact measures stay before the land and on this machine,** one time for a branch, because a loss then has a branch that must explain it.
- **Each random comparison has two counts.** The short one takes at most 30 s with 8 free cores, and GitHub runs it for a land that names it. The one of a night
  is the most rounds that a night makes.
- **A comparison of a night ends itself after 45 minutes,** and says how many rounds it made. **The owner**, on 2026-12-24. Without this, GitHub stopped 18 of 27 kinds
  at the limit of the job in the night of 2026-12-23, so each of them opened an issue without a count, also the ones without a difference. A night with fewer rounds
  than the short comparison does not pass, so that a kind that nearly stopped is seen. A kind can also name the least mean of a count, such as the files of `builds`, because
  random edits that seldom lead to what the kind compares find nothing and pass.
- **The kinds that find the most faults in an hour have two jobs in a night,** with other seeds: `store` and `forms`. The kind passed when both jobs passed.
- **GitHub uses its standard runner and the official Julia.** It also shows that a clean machine with only the needs of the README runs Giulia.
- **A fault of a night opens an issue** with the seed and the command that repeats the round. A second night adds a comment. A fault in the compiler that no
  test finds is only in the summary of the run, because some faults change nothing that a program can see.
- **Rejected:** a smaller count of a night for each slow kind, because
  its speed changes with each change of the compiler, and a count that is too large opens a false issue again. A runner on the machine of the agents, because a
  pull request of a stranger can run code on it. The same seeds each night, because they test the same work again. An agent that starts for each
  fault of a night. A complete run on this machine before each land, because on 2026-12-22 a land waited 10 minutes for free cores. The queue of GitHub, because
  a public repository needs an organization for it. A second try for each red run, because it hides the tests that fail by chance.
- **Cost:** a fault that only much random work finds is up to one day old, and many lands can be between two nights. A
  land needs about 5 minutes, and a land behind a red one needs two runs. A fault that only this machine shows is found after the land.
- **Shown by:** [LandTest.jl](../../test/LandTest.jl) for the queue, and sections 14 to 16 of
  the first plan and 11 to 13 of the second one for the measures.

## 147. A read of the memory of C is one instruction, and its function counts as a C function

**Built** in step 3 of [the plan of the window](../../plan/done/a-program-opens-a-window.md) ([CMemory.gl](../../compiler/CMemory.gl),
[LlvmText.gl](../../compiler/LlvmText.gl), [Summary.gl](../../compiler/Summary.gl), [Machine.c](../../runtime/Machine.c)). **Proposal** 5 of the plan, which the owner
approved on 2026-12-22, and proposals of the assistant in the work on the step.

- **The functions** are those of Julia: `unsafe_load`, `unsafe_store!` and `unsafe_string`, with the place and the count as the last argument.
- **No check.** A read or a write is one instruction. A wrong address ends the run as `crashed`. Only `unsafe_string` looks at its address: the null address
  throws the `ArgumentError` of Julia.
- **The null address** is an address as each other one for LLVM, by the attribute `null_pointer_is_valid` of each function that uses the memory of C. Without it, LLVM takes a
  read or a write there for code that never runs: it can remove the test before it, and the run then goes on with a wrong result.
- **The slot.** Each function has a slot with its name, such as `unsafe_load`. It counts as the slot of a C function without the pure declaration, so the result of a test
  that reached it can be old.
- **Why a slot:** the store does not see what lies in the memory of C. [Decision 128](#128-an-address-comes-only-from-c-and-ptrt-is-a-type-as-vectort-is) says that an
  address comes from C, but `C_NULL + 8` is an address that no C function gave, and a pure C function can give one too. A test could read memory with it, and
  the store would keep its result. The mark is an exact rule for each such case, and the record of a test needs no new part.
- **Where the mark is:** at the start of the function that uses the memory. A mark at each read is a write in a loop, and LLVM then makes no vector instructions. So a test that
  reached the function and not the read counts too, which costs only a run of the test with `--again-outside`.
- **The facts:** a read changes nothing and is no effect outside. A write is both an effect outside and a change of the memory of the run, because C can have the address of a value
  of the program. A read can give another value each time, so it is a no of `same_result`, and a write is one too, as each effect outside
  ([decision 140](#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)). At the safety level 2, each write
  reads the words of the active declarations, and each read looks for an active `same_result`. `unsafe_string` makes a new text, so it is a no of `!makes`, and its result
  is fresh. `unsafe_load` and `unsafe_store!` copy plain values, so they make no value and keep no object
  ([decision 160](#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument)).
- **Rejected:** a check of the address before each read. Only the kernel knows which memory is there, so each read would need a call of the system, and a wrong address inside
  of this memory would still pass. Also rejected: the slot of each C function that gave the address as the reason, because the numbers of an address have no such mark.
- **Cost:** a test that reads the memory of C runs with each `test`, also when it gives the same each time.
  At the safety level 2, a loop that only reads and computes checks `same_result` one time: LLVM knows that a check which fails ends the run, so it takes the check out of the loop.
- **Shown by:** "a program and C exchange random plain structs" of [LanguageTest.jl](../../test/LanguageTest.jl), in which a C library, the program and stock Julia
  agree about 1,000 structs of 25 types; "a run that reads or writes the memory of C marks it, and a wrong address ends it" and "a run at level 2 ends when a method that declares reaches a
  write of the memory of C" there; "a run at level 2 ends when a method that declares `same_result` reads the memory of C" there; "at level 2, a loop that reads the memory of C has vector instructions" there; and "the result of a test that uses the memory of C can be old" of [ServerTest.jl](../../test/ServerTest.jl) and
  [NewServerTest.jl](../../test/NewServerTest.jl).

## 148. The form of the data that somebody made only grows

**Built in [server/Store.gl](../../server/Store.gl) and [server/ComputedTables.gl](../../server/ComputedTables.gl). The two rules and the eight tables: the owner,
2026-12-22.** A store holds what somebody made, and what the system computed from it. A new version of Giulia changes its tables often, and before this each change
needed a new folder.

- **What somebody made only grows.** A new version can add a table or a part of a thing, and it never changes or removes one. So each version reads the data of
  each older one without a conversion.
- **What the system computed has a number.** A server that finds another number throws these tables away and makes them again
  ([store.md](../package/server/store.md#the-two-kinds-of-tables)). The number is a hash, and no person counts it up, because two branches of Giulia could take the same next number.
- **Why:** the four changes of the tables before this decision changed only computed tables. So the data of people never needed a conversion.
- **An addition is never a column.** An older server that writes a row does not know the column, and the newer one can not tell a default value from a real one.
- **Rejected:** a step in the source for each change of the tables. Each step needs a test with an old store, and it gives no way back to an older version.
- **Cost:** all machine code and all results of tests go with the computed tables, so the first run after a new version compiles the whole program again.
- **Shown by:** [StoreFormTest.jl](../../test/StoreFormTest.jl) and the kind `forms` of [run-comparisons.jl](../../test/run-comparisons.jl): random commands before and after a
  server finds spoiled computed tables, against the server in Julia and against a slow reading of all programs.
- **Planned:** a server skips and keeps what it does not know, and a store takes a new server only by a word
  ([the plan](../../plan/pending/a-store-takes-a-new-version-of-giulia.md)).

## 150. A type parameter is a part of its definition, and a type with braces is one name

**Built** in part 1 of step 4 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#19-the-design-of-step-4)
([TypeParameter.gl](../../compiler/TypeParameter.gl)). The owner approved the design of the step on 2026-12-22. **Decisions of the assistant** in this part: the points below.

- **A type parameter is no thing.** `T` stands under its own name in the content of its definition, as an argument does. So a new name for `T` changes only this content, no other definition can
  use it, and a thing with the name `T` gets its number in the text where a type parameter hides it.
- **A type with braces is one name whose text is the whole type,** as `Vector{Int}` was before. `Box{<:Item}` holds the numbers of `Box` and of `Item`, so a rename changes no use. Each type has one
  text: `Vector{<:Any}` is `Vector`, and `where {S<:T} where {T}` is `where {T, S<:T}`.
- **The slot says which calls a method accepts, and it has no name of a type parameter.** `f(a::A) where {A<:Item}` has the slot `f(Item)`, so it is a new text of the method `f(a::Item)`,
  and a merge sees one method. A type parameter that no type can replace gets a number: `f(a::A, b::A) where {A<:Item}` has the slot `f(#1<:Item, #1)`.
- **A type that stands at two arguments is one exact type in Julia.** So `f(a::A, b::A) where {A}` is not `f(Any, Any)`, but `f(a::A, b::B) where {A, B<:A}` is. The limit of a parameter takes its place
  only when each use is a bound from above, and at most one use is the type of an argument itself.
- **A definition that the checker does not know yet blocks what could use it.** A call with as many values as a refused method has this method as its obstacle, unless another method has exactly the
  types of the call. So a call never runs another method than stock Julia does because one is refused. For a type as a value and for a `Val`, the exact types are not enough: `getindex(::Registry, ::Type{Int})`
  wins against `getindex(::Registry, ::DataType)` for the value `Int`. There, a refused method that can take the values is the obstacle too. The slot of a function of the language does not say which type the value
  is, so `registry[String]` waits as `registry[Int]` does.
- **A type that no text names as it is has a space before its brace,** as `Shared {Int}`, `Closure {1, f(Int)}` and `Typeof {width}`. Only the last one has a written form, which is `typeof(width)`
  ([decision 269](#269-typeoff-is-the-type-of-a-function-at-each-place-of-a-type)). The name of a type of a program never has this space. So a
  struct `Shared{T}` of a program is another type than the box of a shared variable, and the program can have each name that it has in Julia.
- **The rule for an own method of an operation** ([decision 143](#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)) reads the name before the braces, and the
  limit of a type parameter. So `Base.length(x::Box{T}) where {T}` is right, and `Base.length(x::T) where {T}` is an error, because it takes each value.
- **Rejected:** a number for each type parameter in the store. The number would say nothing that the place does not say, and each merge would compare one table more. A slot with the names of the
  type parameters: two agents who write the same method with `T` and with `S` would then get two methods. A slot from the rules of Julia for the equality of two types: the compiler does not have
  them, and it would need them for each edit. An error for a struct with the name `Shared`, `Closure` or `Typeof`: three names that a program of Julia can have would then be wrong here.
- **Cost:** some pairs of texts are one method in Julia and get two slots, for example `f(a::A, b::A) where {S, A<:Vector{S}}` and `f(a::A, b::A) where {A<:Vector}`. The check of the definition gives an error
  for such a pair ([decision 174](#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)).
- **Shown by:** `compare_slots` of [SlotComparison.jl](../../test/SlotComparison.jl), which compares the slots of random methods with the types of stock Julia, and the
  comparison of the readers, whose random texts have each new form.

## 151. A tuple in the place of an open type carries the types of its parts

**Built** in part 6.1 of step 2 of the plan [the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples). **The owner** approved
the design on 2026-12-22, and decided that a tuple whose types only the run knows makes no new type. The other points are proposals of the assistant.

```julia
function split_name(text::String)
    return (ncodeunits(text), text)
end
function show_all(items::Vector{Any})
    push!(items, split_name("a"))
end
```

- **A tuple with a known number of parts is its parts,** as a struct that can not change. `split_name` gives two registers, and no value in memory.
- **In the array `items`, the tuple is one pointer** to the count, the type number of each part, and the values: `type Tuple | 2 | Int, String | 1 | "a"`. The number before it is that of the slot
  `type Tuple` for each tuple.
- **Why:** a program that runs for days meets always new lists of types, such as those of the rows of a table. With a type number for each list, each list would make a description that stays until the
  process ends.
- **The checker knows the exact types where the text gives them.** So `isa` tests the parts one time, and then the code reads them as fields.
- **`==` of two tuples is a small method of the language,** as that of two arrays ([decision 143](#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)). For
  two pairs, its tree is `return a[1] == b[1] && a[2] == b[2]`. So a part that is a struct gets the own `==` of the program, and an edit of this `==` reaches each caller.
- **A call compares the types in a tuple at each run of it** ([decision 323](#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows)). [Decision 283](#283-the-run-process-gives-the-exact-type-of-a-tuple-when-the-code-asks-for-it) gives `typeof` of
  such a tuple.
- **Rejected:** the number of the tuple type before the values, for the reason above. **Rejected:** a box for each part. A tuple of four `Int` would then have five values in memory.
- **Cost:** the place of a part depends on the types before it. When the code does not know these types, it asks the run process, which walks over the parts.
- **Shown by:** [TupleTest.jl](../../test/TupleTest.jl), which compares each form with stock Julia.

## 152. A method declares which exceptions can leave it, and the run ends where another one is thrown

**Built in [Summary.gl](../../compiler/Summary.gl), [Checker.gl](../../compiler/Checker.gl) and [FactsAnswer.gl](../../server/FactsAnswer.gl), and
the check of a run in [LlvmText.gl](../../compiler/LlvmText.gl) and [Machine.c](../../runtime/Machine.c)** by step 6 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **The fact, and that an agent can declare
it: the owner, 2026-12-19 and 2026-12-20. The form of the data, the two words, and the check of a run: a proposal.** The compiler finds the types of the
exceptions that can leave a method. The fact is a yes when there are none.

```julia
function get_part(values::Vector{Int}, index::Int, count::Int)     # can throw `BoundsError` and `DivideError`
    return div(values[index], count)
end

function get_half(values::Vector{Int}, index::Int)
    requires(index >= 1 && index <= length(values))
    declares(!throws)                                       # yes by the declaration
    return get_part(values, index, 2)
end
```

- **The data are the types, by their names and in order,** because a fault of a program is an exception with a type
  ([decision 50](#50-a-fault-is-an-exception)). An unknown fact has the list, and `Any` in it says that nothing is known. The compiler never gives a no,
  because it can not say that the run comes to a step that throws, as for the fact that a method ends
  ([decision 138](#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end)).
- **The exceptions of a `requires` and of a measure are the fault of the caller.** They are a second list of the summary. The fact of the method does not have
  them, and the fact of its caller does. **Rejected: one list.** Then no method with a `requires` can declare that it throws nothing.
- **Two words:** `!throws` says a yes, and `throws` says a no and names the types that remain. A type stands for each type under it. The declaration counts only
  where the compiler finds a type that the declaration does not have. Else it gives a warning. No step that throws is an error against it.
- **The run checks the declaration at the safety level 2,** at the throw. A method that declares has a record in its frame, and the machine reads the records of the
  calls that an exception leaves. So the run ends at the place of the throw, with the calls that wait, and the reason is "`get_half(Vector{Int}, Int)` declares
  `!throws`, and its run threw `DivideError`". No `catch` takes this end, as for each other declaration.
- **Rejected: a hidden `try` around the body** that tests the type and throws the exception again. Each call then pays for a handler, and the run ends
  after the throw, where the place of the exception is lost.
- **What the check costs:** 1 ns for each call of such a method. A throw reads one record for each such call that it leaves. A method with a record has no copies
  in its callers at the level 2, as a method with a measure.
- **A full stack and full memory are no part of the fact.** They depend on the calls before this one and on the machine, so with them no method has a yes.
  An exponent of a float outside of its range and `free_address!` of a value without a fix end the run and are no exceptions, so the fact does not have them either.
- **Shown by:** "a method declares which exceptions can leave it" in [CheckerTest.gl](../../test/CheckerTest.gl), "the types of the exceptions that can leave a method" in
  [QuestionTest.jl](../../test/QuestionTest.jl), "a run at level 2 ends when an exception leaves a method whose declaration does not name it" in
  [LanguageTest.jl](../../test/LanguageTest.jl), with stock Julia, and the tests of the same rule in [NewServerTest.jl](../../test/NewServerTest.jl) and [BuildTest.jl](../../test/BuildTest.jl). In [LanguageTest.jl](../../test/LanguageTest.jl) and in the comparisons `language` and
  `conditions`, each exception that ends a run must be in the list of the method.

## 153. An element without a value is the address 0, and each read of an address checks it

**Built in [Layout.gl](../../compiler/Layout.gl), [LlvmText.gl](../../compiler/LlvmText.gl) and [Machine.c](../../runtime/Machine.c)** by part 4.1 of
[the language gets the values of Julia](../../plan/pending/the-language-gets-the-values-of-julia.md#how-part-41-is-built). **The rule that a number is 0 and that another element throws
an `UndefRefError`: approved by the owner with the design, 2026-12-22. The form in memory and the place of the check: proposals of the assistant.** `Vector{T}(undef, count)` gives an array with elements that
have no value.

- **Why the address 0:** the memory of a new array is 0 already, no value has this address, and a search for free memory skips it. So the array needs no list beside it.
- **Why a check at the read:** the type of an array does not say whether an element has no value, so each read of an address from an array has the check, also in a program without `undef`. An
  element that is a number has none.
- **Cost:** 2.1 % more bytes of machine code for the sources of the compiler (1,204,049 to 1,228,881 bytes), and 1.8 % more instructions when the compiler
  compiles a fixed source. The program `Bodies`, whose rounds read 10,000 structs from an array, needs 6.6 % more instructions. A time showed no difference outside its noise of about 3 %.
- **What it changes in the facts:** a method that reads an address from an array can throw an `UndefRefError`, so the fact "throws nothing" is unknown for it, as it is for the index.
- **A field without a value** has the same form, and only some reads have the check ([decision 206](#206-an-empty-field-is-the-address-0-and-only-a-field-that-a-new-leaves-empty-has-a-check)).
- **Rejected:** a type of its own for an array that can have such elements. Julia has one type, so a call with the array selects the same method.
- **Rejected:** a value of each type for the elements, such as an empty text. Julia throws, and a wrong value hides the fault.
- **Rejected:** no check while no code of the program makes an array with `undef`. The first line with `undef` would then make each function that reads such an element compile again.
- **Rejected:** the check at the end of the function that made the array. The array can leave the function before, and Julia permits it.
- **Shown by:** [SmallFormTest.jl](../../test/SmallFormTest.jl), also with a search for free memory at each new value, [InstanceTest.jl](../../test/InstanceTest.jl) for the print, and the comparison `language`.

## 154. A method keeps a set of restrictions, and each caller can rely on it

**Built in [Restriction.gl](../../compiler/Restriction.gl), [Cause.gl](../../compiler/Cause.gl) and [Summary.gl](../../compiler/Summary.gl)** by step 1 of
[a function keeps a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md). **Named sets that a function uses, and an error for code against them: the
owner, 2026-12-22.** The rest is a proposal in the plan, which the owner approved. A restriction is a fact of a method that must be a yes. A constant gives some
restrictions a name, and a method names the restrictions and the sets that it keeps:

```julia
const Algorithm = restrictions(!outside_effect, exact_types)

function count_long(names::Vector{String}, limit::Int)
    keeps(Algorithm, !writes)
    count = 0
    for name in names
        if ncodeunits(name) > limit
            count = count + 1
        end
    end
    return count
end
```

- **The compiler shows each word, or the method has an error.** The words are `!outside_effect`, `!writes`, `ends`, `same_result`, `!throws` and `exact_types`. The error
  stands at the step that is the cause, and it names the word, its set and the way through the calls. It is an error too when the compiler can not say the fact.
- **A promise does not count.** A `declares` and a measure are promises, which only a run checks. The summary of a method says for each fact whether the value rests on a
  promise in what the method calls, and `explain --facts` shows it.
- **A caller reads the word of its callee as a yes,** also when the callee breaks it. The callee has the error then, one time. So an edit of the body of a method that keeps a set
  runs the rule of no caller again. In a cycle of calls this does not hold for `ends`: two methods could rely on each other and never end.
- **`exact_types` is a fact for restrictions only.** No step of the method, and none of what it calls, has a cost that depends on a type that only the run knows: a call that
  selects its method ([decision 106](#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)), a call of a value whose code the run finds
  ([decision 142](#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)), a value that gets a box
  ([decision 100](#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)), a `===` of two values or of two fields of open types, an `objectid` of a value whose type is open, a
  `typeof` of a value that can be a tuple whose type only the run knows
  ([decision 283](#283-the-run-process-gives-the-exact-type-of-a-tuple-when-the-code-asks-for-it)), a `hasmethod` that asks the run, and a field that the run finds by its name ([decision 158](#158-a-run-gets-the-names-of-the-fields-beside-its-table)). The compiler sees each such step, so no `declares` has this word. An exception is in a box each time, so a throw is no such step. The same is true for
  a value that a `with` gives a scoped value of an exact type ([decision 159](#159-a-scoped-value-has-its-first-value-in-a-method-and-the-run-takes-back-what-a-with-set)). A value without
  data, such as one of a struct without fields, needs no box, and neither does a number of the text.
- **A tuple is its parts, so it breaks `exact_types` only where the run must find a part** ([decision 151](#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts)):
  a tuple in a place of an open type gets a box, `pair[index]` and a `for` choose between parts of different types, and a value of an open type becomes a `Tuple{Int,Any}`. A method can
  give `(text, 1)` as its result, take it apart, and read `pair[2]`, and it keeps the word.
- **A closure is no method, so it has no `keeps`.** A method that calls its closure has the facts of the code of the closure. So a step in the closure breaks the set of the method, and
  the error stands at the call. The call of a value whose code only the run finds breaks each word, until an argument can keep a set too (step 3 of the plan).
- **Rejected: parameters of the compiler,** which each part of it reads. One forgotten place makes a proof wrong, and each combination needs its tests. The rule reads the
  facts of the steps that the compiler found, with the steps that the compiler itself added, such as a box.
- **Rejected: a set that each callee must name.** One set then spreads over each function that it reaches.
- **What it costs:** a method without a `keeps` has no new question and no new code. The machine code of a method is the same with its `keeps` and without it.
- **Shown by:** "a method that breaks a word of its set has an error at the step, in the method itself and in a callee" and "a word of a set rests on no promise, and no cycle of calls
  keeps `ends`" in [CheckerTest.gl](../../test/CheckerTest.gl), "a fact that rests on a promise says so, and a caller reads what a method keeps" in
  [QuestionTest.jl](../../test/QuestionTest.jl), and the comparisons `questions` and `conditions`, with random sets.

## 155. `popfirst!` leaves the other elements at their places

**Built. The owner approved it.** `popfirst!` is a function of the language, beside `pop!`. The library can not write it well: the language could only take the last element
out of an array, so each other element had to move, and a queue with 10,000 elements needed 2.9 us for each one.

- **The array starts at a later element of its block,** and the 8 bytes before this element hold the number of the dropped ones as a negative number. A block holds its room at
  this place, which is never negative ([memory.md](../package/runtime/memory.md#an-array-that-drops-its-first-elements)). So an array has no new word, and a program without `popfirst!` has the same code.
- **Rejected: a fourth number in each array.** It costs 8 bytes and one more write for each array of each program.
- **Elements whose size is no multiple of 8 bytes move.** A dropped `UInt8` has one byte, and the number needs 8. A move of 8,000 bytes needs 33 ns.
- **A full array that dropped as many elements as it has uses their places again.** Else it gets a block with twice the room. So each element of a queue moves about once.
- **A report that compares two runs** counts each element as changed, because each one has another index then. The two runs must ask for the same memory, and one of them can drop elements where the other one moves them.
  So after a changed call, the comparison gives both arrays the smaller room and the smaller number of dropped elements, and a traced run moves each array that grows.
- **Shown by:** [QueueTest.jl](../../test/QueueTest.jl) and the comparison `queues`, with 21 types of elements of 0 to 40 bytes, against stock Julia, also with a search at each value and at each check that moves each page
  it can; and "an array that dropped its first elements" in [ExplanationTest.jl](../../test/ExplanationTest.jl). [drop-first-items-times.jl](../../probe/drop-first-items-times.jl) measures the time.

## 156. A git branch follows a branch of the store

**Built in [server/GitBranch.gl](../../server/GitBranch.gl). That the common program is a branch, and that git follows it: the owner, with the approval of
[the plan](../../plan/pending/a-team-has-a-common-program.md), 2026-12-22. All that follows here: choices of the assistant.** A branch can have the setting `git`. Then each move
of the branch gives one commit, with the files of `giulia save` and the text of `--message` ([git.md](../package/server/git.md#a-git-branch-that-follows)).

- **Why:** a person reads the newest program and its history on a web page of git, and no agent must think of a `save` and a commit.
- **A list in the store has each commit until git has it.** The entry comes in the transaction that moves the branch, so a crash loses none. The entry has the text, the time and the
  author, so a later try finds the commit that an earlier try made, and makes none two times.
- **A fault of git refuses no move.** The commits wait, and the answer and `giulia branches` say why. **Rejected:** a move that is refused when git fails. Then a full disk or a lock file of another
  git stops all agents.
- **One request at a time moves such a branch,** from the read of the newest program to the commit. So the list and git have the order of the moves. A branch without the setting takes no
  lock.
- **`git fast-import` writes the commits,** and no folder has the files. A commit after an edit of one definition writes three files or less, for each size of the program.
- **Each commit of another writer that changed a file of the program must come into the store first,** also when its text did not change the program. The store can not know what the
  files mean before a `load`. **Rejected:** a commit that goes on without them, because it takes the work of a person back, and nobody sees it.
- **The change of another writer comes back into git as a merge commit.** The commits that waited keep the parent that they had. **Rejected:** these commits on top of the other one. Each of them
  has the files of a program without the change, so each of them would take it back until the merge.
- **Git ends its work when the server ends.** Each other process of a request ends with the server, but a kill of git leaves a lock file, and a person must delete it.
- **Cost:** the store keeps each program that git has. In a program of 10,000 functions, a commit adds about 60 ms to an edit of one function, and about 0.4 s to a merge into a branch that did not
  move, because the program of the other branch is then not in memory. These two numbers are from a machine with other work.
- **Shown by:** [GitBranchTest.jl](../../test/GitBranchTest.jl), and the kind `git-moves` of [run-comparisons.jl](../../test/run-comparisons.jl).

## 157. The run process joins the values of a text, and only plain values have a text

**Built in [Parser.gl](../../compiler/Parser.gl), [Printer.gl](../../compiler/Printer.gl), [Checker.gl](../../compiler/Checker.gl),
[LlvmOperation.gl](../../compiler/LlvmOperation.gl) and [Machine.c](../../runtime/Machine.c)** by step 2 of
[a program prints values and reads numbers](../../plan/done/a-program-prints-values-and-reads-numbers.md). **The owner,** on 2026-12-22: `"$name"` and `string` are in the
language, and the owner approved the rules P1 and P2 of the plan with it. The other points are proposals of the assistant in the work on the step.

```julia
function describe_step(count::Int, from::Symbol, to::Symbol)
    return "Move disk $count from $from to $to"        # the text of `string("Move disk ", count, " from ", from, " to ", to)`
end
```

- **`string` is a function of the language, with its code in C.** A function in Giulia needs `f(items...)` and type parameters, which do not exist yet.
- **The run process joins a number, a `Bool`, a `Char`, a `String`, a `Symbol` and `nothing`, with an exact type.** The print of each other value is code of the language, which gives a text
  ([decision 181](#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language)).
- **The tree keeps `"$a: $b"` as an own node, and not as a call of `string`.** So the printer gives back the form that the agent wrote. The children of the node are
  a text, a value, a text, and so on, with an empty text where two values meet. The checker and the writer of the code have one function for the node and the call.
- **A name in a text is a use as each other one.** So `rename`, `uses`, a merge and the code of a request need no rule for it. The text of a request gets `$(var"…")` in the
  place of `$name`, because a number of a thing is no name that can follow a `$`.
- **One printed form:** `$name` when the next byte can not belong to the name, and `$(name)` else. The lexer of Julia takes each letter of Unicode after a `$name`, and also
  `!`. So Giulia refuses `"$aé"` with a message, and does not read it as `a` and `é`.
- **The code gives the parts to the run process in a row on the stack.** The search for free memory reads the stack, so it keeps the texts of the parts and does not move them
  during the allocation. **Rejected:** a text for each value and then a join, which makes one more value in the memory for each number.
- **Cost:** a new kind of node, one name of the language, and one entry of the machine. A program with an own function `string` gets an error with this version of Giulia, and
  a `rename` of the function repairs it.
- **Shown by:** the texts of random values and the functions `run_text_of_values` to `run_same_texts` in
  [LanguageTest.gl](../../test/LanguageTest.gl), the forms in [ReaderTest.gl](../../test/ReaderTest.gl) and [PrinterTest.gl](../../test/PrinterTest.gl), "the names in a text" in
  [BinderTest.jl](../../test/BinderTest.jl), and the random programs of [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl).

## 158. A run gets the names of the fields beside its table

**Built in [OpenField.gl](../../compiler/OpenField.gl), [Code.gl](../../server/Code.gl) and [Machine.c](../../runtime/Machine.c)** by step 2 of
[a field is found by its name](../../plan/pending/a-field-is-found-by-its-name.md). **The owner agreed to it on 2026-12-22.** An open use of a field
([decision 53](#53-an-open-use-of-a-field-keeps-its-name)) compares names when the program runs. The names come with the request of the run, as the names of the types do. No
block of code and no description of a type holds the name of a field.

- **Why:** a new name of a field then compiles nothing, as for each other new name.
- **Only a run whose code has an open use gets the names.** Each other run costs nothing more.
- **Rejected: the names in the description of the type.** A new name then changes the block of the type, and each block of code that has the description.
- **A request of an instance with an open use gets the names and the descriptions of each struct that a run of the store had,** because a variable can hold a value whose struct the
  code of the request does not name. **Rejected: the names of each struct with each update.** Most requests have no open use, and would send them for nothing.
- **A use with the number of a field whose object gets an open type has an error,** and the compiler does not put the name back. **Rejected: the name comes back.** The use can
  then mean the field of another struct, which nobody wrote. The other way is safe: an open use gets its number when the compiler knows the struct.
- **In a general code, such a use keeps its number,** when the object can be a value of only one struct with fields, and this struct has the field. `box.value` with `box::Box{T}` has the type `Box`
  there. The run finds the field by its name of now, and the row in the record of a test holds the place of the field. **A decision of the assistant** of 2026-12-24. **Rejected: the name in the
  code.** A new name of the field then compiles the code again. **Shown by:** "a general code reads the fields of a struct with type parameters" in
  [TypeParameterServerTest.jl](../../test/TypeParameterServerTest.jl).
- **`x.size` with `x::Union{Nothing,Label}` holds the number,** when the union has one struct and no other member has fields. A new name of the field then reaches this use too.
  **Rejected: the use stays open.** The most common test in a program is `=== nothing`, and a use without it means only this one struct.
- **A struct with two fields of one name ends the run too,** because the name does not say which field the use means. A new name or a merge can make such a struct.
  **Rejected: the first field.** The result would then depend on the order of the fields, and nobody would see that the name is not clear. The random comparison `proof` found this case.
- **What the language does not have ends the run without a `catch`:** a field that only Julia has, and a value that Julia converts when only the run knows the type
  of the field. **Rejected: a `FieldError`.** The program would then go
  on in another way than in Julia. The variable that a closure uses is such a field, and so is each name in a tuple, because the type of its `FieldError` has no value in the language.
- **A use such as `item.value` can read a `WeakRef`,** so the fact "the same result each time" of its method is unknown. The method can declare `same_result`, and the run looks at the value.
- **Shown by:** "a field that a use finds by its name" in [BinderTest.jl](../../test/BinderTest.jl), and in [LanguageTest.gl](../../test/LanguageTest.gl) the functions
  `run_open_fields`, `run_union_fields`, `run_open_field_writes` and `run_many_open_fields`, each with the result of stock Julia.
  [OpenFieldTest.jl](../../test/OpenFieldTest.jl) has the fields that hold a tuple, a function or a weak reference, and each use that ends the run. "a test runs again only
  when a field that it found by its name changes" in [ServerTest.jl](../../test/ServerTest.jl) and in [NewServerTest.jl](../../test/NewServerTest.jl) shows the record.

## 159. A scoped value has its first value in a method, and the run takes back what a `with` set

> **Status:** a proposal of the assistant inside of the design that the owner approved on 2026-12-22 · **Read more:** [language.md](../package/compiler/language.md#scoped-values),
> [machine-code.md](../package/compiler/machine-code.md#scoped-values)

A program has no global state. A value that many calls need, such as the depth of a print, is a scoped value, as in Julia:

```julia
const DEPTH = ScopedValue(0)

function print_deep(limit::Int)::Int
    if DEPTH[] == limit
        return DEPTH[]
    end
    return with(() -> print_deep(limit), DEPTH => DEPTH[] + 1)
end
```

- **The first value is the result of a method that the compiler makes,** the slot `first DEPTH()`. So the type of a read, the record of a test, the edit of a first value in a program that runs, and the
  report of a fault need no rule of their own. **Rejected: the first value in the code of each read.** Then an edit of it changes the code of each reader, and also the tests run again whose `with` always
  sets the value.
- **The compiler knows `with`, and its pairs are a part of the call.** So a `with` needs no `Pair` and no type parameter, and the compiler checks each value.
  **Rejected: a scoped value as a value,** which a program can give to a function. Then nobody knows from the text which scoped values a method reads.
- **The run has a list with one address for each slot.** A read is one load and one test. The list has room for the 2^24 slots that a program can have, and it needs memory only for the pages with a scoped
  value. **Rejected: a list that grows,** because it needs more code in the run process of each executable. **Rejected: a number for each scoped value,** which the
  run gives when it first loads code that names it. Then the run process has a second table of names.
- **The end of a `with` is no `finally`.** Each change keeps its place in the stack, and an exception takes back each change below its handler, as for the records of the measures
  ([decision 152](#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown)). **Rejected: a handler for each `with`.** Each variable around it then lives in the frame, and
  its method has no copies.
- **For the facts, the scoped values are one more argument of each method.** The summary of a method has an object for all that the scoped values have at the call, and one for its parts, as for an argument. So a
  read gives this object, a write to it breaks `!writes`, and a new task holds it. A summary names the scoped values that the method can reach. A call hands the object of its
  caller on when the called method reaches a scoped value that no `with` around the call gives, and a `with` adds its values for its call. So a method that changes only an array of its own `with` keeps `!writes`.
  **A proposal of the assistant** in step 12 of
  [the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **Rejected: an unknown object for each read,** with a rule for the object that a declared method gives and
  one for a `with` around a new task. Both rules guard one way each, and the next form that hands on a scoped value needs another one.
- **What a method can reach when the compiler does not know its calls: each scoped value of the program that can have an object which a write can change.** The input `ASK_SCOPED_VALUES` has the scoped values of the program. A summary
  that rests only on a `declares` reads it, and so do the facts of a new task, which also keeps a text. Such a method can put the object of a scoped value into an argument that it changes, and a later call can change it there. So
  a method that gives its own counter two times to a caller of such a method has no `!writes`, and its `declares(!writes)` is an error. In a program without such a scoped value it has the fact, and an edit that adds the first
  one starts these methods again. **A proposal of the assistant.** **Rejected: one mark for all scoped values,** without the input. Then each program pays with refused declarations for an object that it does not have.
- **What a call puts into an object does not count for the changes of this call.** A summary names what the arguments hold at the start of the call. The solution keeps what each call stores apart from what the other steps store
  (`get_start_contents` in [Summary.gl](../../compiler/Summary.gl)). In a loop, the call finds what it stored in the pass before, so there it counts. **A proposal of the assistant.**
- **What it costs:** less than 1 ns for a read in a `with`, about 1 ns for a read of the first value, and about 6 ns for a `with` with one value. Stock Julia needs 18 to 22 ns, 7 ns and 16 to 22 ns. A function without a scoped value has the same code as before.
- **What differs from stock Julia:** two pairs with one name, and a `with` without a pair are errors. [Decision 354](#354-a-computed-first-value-of-a-scoped-value-is-the-value-of-a-constant) has what a computed first value has.
- **Shown by:** [ScopedValueTest.jl](../../test/ScopedValueTest.jl) with stock Julia, [ScopedValueServerTest.jl](../../test/ScopedValueServerTest.jl) with both servers, the comparison `scopes` with random programs
  ([ScopedComparison.jl](../../test/ScopedComparison.jl)), and [scoped-value-measures.jl](../../probe/scoped-value-measures.jl).

## 160. A summary says whether a call makes a value, and what keeps an object of an argument

**Built in [Summary.gl](../../compiler/Summary.gl), [FactsAnswer.gl](../../server/FactsAnswer.gl), [LlvmText.gl](../../compiler/LlvmText.gl) and
[Machine.c](../../runtime/Machine.c)** by step 7 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **The two facts, and an object for each
step that makes a value: the owner, 2026-12-19 and 2026-12-22. The rest: a proposal.** The memory of a value can go back early only when nothing holds the
value any more, so a caller must know what a call keeps.

```julia
function add_total!(totals::Vector{Int}, items::Vector{Int})            # makes a value, because `push!` can grow the array; keeps nothing
    push!(totals, length(items))
end

function add_group!(groups::Vector{Vector{Int}}, group::Vector{Int})    # `groups` keeps `group`
    push!(groups, group)
end
```

- **"Makes nothing" is a no when a step takes memory for a value:** an array, a struct that can change, `copy`, `push!`, a text or a symbol that is made, a
  value of an exact type in a place of an open type, which gets a box, the exception that a `catch` gets, `objectid` of a value that can change, and
  `fix_address!`. A struct that can not change is a part of its place. A written text is a part of the program, and so is the box of a number of the text. None of
  them needs memory.
- **A use of a field by its name makes a value only when the run needs a box for it:** the run process gives the value of the field as a value of an open type, so a number in the field gets a
  box, and an array does not. A new value for such a field gets its box too, and so does a number of an open type that
  changes for a place with a type ([decision 172](#172-the-run-process-computes-an-operation-with-open-types)). A part of a tuple with names that the run finds by its name always counts, because the tuple goes to the run process
  as a value of an open type. A field with a tuple type such as `Tuple{Any,Int}` always counts too, because the code takes the parts out of a value of an open type.
- **A closure needs no memory, but each variable that it shares with its method does:** the variable lies in a box ([decision 20](#20-a-closure-is-named-by-its-place)). A closure
  is a struct that can not change, so it only needs a box in a place of the type `Function`. A closure that puts an argument into a shared variable lets the box
  keep it, and nothing more when the box goes away with the call. For the call of a value whose code the run finds, both facts are unknown.
- **A tuple needs no memory, but some of its places do:** it is a part of its place, as a struct that can not change. In a place of an open type it lies in memory. A part of
  an exact type gets a box in a place such as `Tuple{Int,Any}`, also when a tuple comes out of an open place into this one. And `pair[index]` with an index that only the
  run knows, or a loop over a tuple, puts a tuple whose parts have more than one type into memory.
- **"Keeps nothing" is a no with its data:** for each argument and for C, the objects of the arguments that it can hold after the call, and those of the
  result. An argument that keeps its own parts, as in a swap of two fields, keeps nothing new. C keeps the address of each value that a C function
  without the pure declaration gets, and of a value of `fix_address!`.
- **A call puts into its arguments only what the summary says.** Before, each changed object of a call could hold everything that the call reaches. When the
  objects of the called method come from its declaration, this is still so, and "keeps nothing" is unknown.
- **Both facts speak about a call that comes back.** An exception that leaves the call can hold each object that the call reaches: a `BoundsError` holds
  the array. **Rejected: an exception as a keeper.** Then each method that reads an element of an argument keeps the argument.
- **A value that only an exception needs does not count:** in a block whose last statement throws, no statement after the last `return`, `break` or `continue` comes
  back. So `error("there is no field " * name)` after a loop that returns the field leaves the fact as it is. A `try` with a `catch` makes a value in each case, the
  exception.
- **`declares(!makes)` counts where the compiler can not say,** as in decision 122: a computed no is an error at the first step that can make a value,
  and a computed yes gives a warning. The compiler can not say it for a call that selects its method when the program runs. "Keeps nothing" has no word in a
  `declares`, because its check needs a search of the memory at each end of a call.
- **Both facts are words of a `keeps`,** as each fact ([decision 154](#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)). The run needs no check there, because the
  compiler shows the fact.
- **A step stands where the value goes to its place.** The value of a `with` gets its box in the method with the `with`. The first value of a scoped value is the result of a method of its own, so
  a read that needs a box for it is a call of this method.
- **At level 2, the run compares the bytes that it took before the method and at each end of it.** So the values of the conditions count, and an exception
  that leaves the method has no check. The number only grows, so a search for free memory in the method changes nothing. The reason is "`read_size(Shape)`
  declares `!makes`, and its run made a value". **Rejected: a stop at the first value,** because the method can still end by an exception, and then
  the declaration is not broken. **Rejected: the place `next` of the room alone,** because a search moves it without a new value.
- **A yes that needs the declaration of a called method rests on a promise,** as for each other fact
  ([decision 154](#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)). A use of the memory trusts only a yes without a promise: a wrong declaration must never free
  a value that lives.
- **Stock Julia has no check,** because it makes other values than the language.
- **Two facts and not one,** because `add_total!` has a no and a yes. A value in the stack needs the second fact, and the limit of the memory of a
  call needs the first one.
- **Shown by:** "a run at level 2 ends when a method that declares `!makes` made a value and comes back" in
  [LanguageTest.jl](../../test/LanguageTest.jl), [MadeValueTest.gl](../../test/MadeValueTest.gl), [KeptObjectTest.gl](../../test/KeptObjectTest.gl), and `explain --facts` in [NewServerTest.jl](../../test/NewServerTest.jl). In the comparison
  `language`, each method of a random program that makes nothing declares it, so a run ends when the compiler was wrong. Stock Julia compares, after each call of a method,
  what the result and the objects of the arguments hold with the summary of the method. And the fact "makes nothing" of each method must be that of its machine code: no
  step that comes back takes memory in a method with a yes, and a step takes memory in a method with a no ([KeptObjects.jl](../../test/KeptObjects.jl)).

## 161. An executable calls the methods of a value of an open type without the run process

**Built in [SelectionCode.gl](../../compiler/SelectionCode.gl)** by a round of step 7 of
[the plan of the measures](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md). **The owner** asked for the direct calls on 2026-12-22, and approved
the exception to [decision 67](#67-an-executable-has-the-same-form-of-code-as-the-tests) on 2026-12-23: the slot `select f(T)` has a second form of code, *direct code*, for a run that
records no selection.

```julia
abstract type Shape end                       # with the structs Circle, Square and Tag

area(shape::Circle) = …                       # the direct code of `area(shape)` with `shape::Shape`:
area(shape::Square) = …                       #   a Circle or a Square → call its method; each other type → ask the run process
name(shape::Tag) = …                          # the direct code of `name(shape)`:
name(shape::Shape) = …                        #   a Tag → call its method; each other type → call `name(Shape)`
```

- **The rule:** direct code tests only exact types that a method names, and only when one method surely wins for them: it takes all values of these types, and it accepts fewer types
  than each other method that can fit. So it never selects another method than the run process ([decision 106](#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)).
  When one method surely wins for all values that the tests leave, the code calls it at the end. Else it asks the run process, which also finds the faults.
- **A keyword and a written type of an `invoke` get no test,** because their values select no method. The code gives a keyword to the method that wins, and a method must take each value
  of the written type to win.
- **The tests keep the call of the run process.** The record of a test names the method for each list of types
  ([decision 107](#107-the-record-of-a-test-names-each-method-that-a-call-with-values-of-open-types-selected)), so a new method runs again only the tests whose selection it changes. Direct
  code records nothing. So the edits and the tests of an agent cost what they cost before.
- **Who uses it:** an executable, and the server, which is an executable of the compiler. `giulia run`, an instance and the report of a fault keep the code of the tests, because they take a new
  program while they run, or they need the record.
- **Rejected:** direct code in the tests too. A method that takes all types then has one row for all of them, so a new method runs more tests again than it changes. And each new method makes a new
  code of each call that it can fit.
- **Cost:** two forms of one kind of code. The random programs of the comparisons `language` and `memory` run with both forms, and `executables` compares each executable with the code of the tests.
- **Shown by:** "direct code gives the results of stock Julia for each form of a call with a value of an open type" and "direct code tests a list of types only when one method surely wins for it" in
  [LanguageTest.jl](../../test/LanguageTest.jl), and [open-call-limit.jl](../../probe/open-call-limit.jl) for the largest count of tests.

## 162. The next search starts after 32 times the bytes that live, from 64 MB to 256 MB

**Built in [Machine.c](../../runtime/Machine.c)** by round 3 of
[the plan of the measures](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md). **The owner** asked for a limit that follows the memory in use on 2026-12-22. **The
numbers, and the search that gives up, are a proposal.** After a search, `compute_search_size` gives the bytes that the run can take until the next one:

- 32 times the bytes that live, but at least 64 MB and at most 256 MB.
- In a small region, at most a quarter of the region ([decision 92](#92-a-search-moves-the-values-of-each-nearly-empty-page)).
- When more bytes live than this, as many as live, so all searches together cost about as much as the new values.

The first search of a run starts after 64 MB. Before it, the machine does not know how many bytes live. So the first search **gives up** when it finds that more than 2 MB live, which is 1/32 of the
new bytes. It then changes no value, and the next one starts when the run took 256 MB. That one goes to its end.

- **Why it follows the live values:** a search costs time for the values that live, and almost nothing for the dead ones. A program with few live values can search often. It then uses the same pages
  again, and needs 67 MB in place of 262 MB. The compiler has 80 MB and more of live values, and with 64 MB for each program it needed 31 % more instructions.
- **Why the first search can give up:** a run that takes 64 to 256 MB has no search with one limit of 256 MB. In a build of the compiler almost all of these bytes live. Without this rule, a build
  without an edit needed 2 % more instructions with a first search after 64 MB, and 7 % more with a first search after 128 MB. With the search that gives up, it needs 0.1 % more.
- **Why only before the first search that ends:** each search starts with a clear of the marks. After a search that ended, the marks say which values of the older pages were alive, so
  a search that gives up would lose this
  ([decision 91](#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value)). A search of an arena ends too, so it counts here. A search that gives up clears its own marks again,
  because the next arena takes the pages of an arena that ended, and it does not clear the marks of a page that got its values after the last search.
- **Why not less than 64 MB:** with at least 8 MB, small programs need 10 MB, and two programs of the measure are 14 to 20 % faster, because their pages stay in the cache of the processor. But three
  programs then need 3 to 13 % more instructions.
- **A request of the server** has another limit ([decision 187](#187-a-request-of-the-server-searches-for-free-memory-late)).
- **Rejected:** one limit of 128 MB for each program. A small program then needs two times the memory that it needs now, and the build of the compiler gets its search at the worst time.
- **Rejected:** a second early search at 128 MB, which gives up when more than 4 MB live. The compiler has many small values, and a search follows each of them, so
  the build then needed 3.5 % more instructions.
- **Cost:** the marks of at most 2 MB of live values, one time for each run that takes more than 64 MB. The searches with a setting of the tests, `GC.gc()` and the search without a free page never give up.
  After a search of an arena, the first search of the common memory goes to its end, also with more than 2 MB of live values.
- **Shown by:** "the limit of a search follows the values that live" in [BuildTest.jl](../../test/BuildTest.jl), which counts the searches of three runs and checks their values.

## 163. The file `origins` in git says where a definition came from

**Built** in step 4 of [the plan of the small merge](../../plan/pending/a-merge-brings-single-definitions.md) ([SavedOrigins.gl](../../server/SavedOrigins.gl),
[git.md](../package/server/git.md#where-a-definition-came-from)). **The owner** approved the file with the plan on 2026-12-22. The form of a line and the rules below are
choices of the assistant. A program that has entries for single definitions ([decision 134](#134-a-small-merge-notes-an-origin-for-each-definition)) has one more file in
git. Each line names a definition and the hash of the files of a program that it came from:

```
412(Int) 9c1e40d2…7b
```

- **Why a hash of the files:** it is the name that a program has in each store, and `hash` has it already. A number of a program means something only in one store.
- **Only programs that git has:** a line names the nearest programs that a `save` wrote, a `load` read or a commit of the server has, in the graph of its definition. Another store can never get
  a program that git does not have. When the nearest one is older than the program of the entry, a later merge in another clone starts from there.
- **A program always has the same files.** The store keeps the lines in the table `saved_origins`, when it writes or reads the program for the first time. **Rejected:** a new
  computation in each `save`. The file then changes when git gets a nearer program, although nobody edited the program.
- **An entry can wait.** When a store reads a line about a program that it does not have, the entry waits in the table `waiting_origins`. The load or the save
  that brings this program gives the entry its place. **Rejected:** a refusal of the load, because the other branch can come later. The start of a server
  also looks for these programs, because an older version of Giulia brings one without a look at this table.
- **Both tables are new, and no table got a column** ([decision 148](#148-the-form-of-the-data-that-somebody-made-only-grows)). So a store that does not have them needs only two
  empty tables. Each program that they name has a row in `kept` with the reason `origins`, as that decision asks. A program without a row in `saved_origins`
  has no file `origins` in git, which is right for each program that a server without this file saved. Both tables hold texts and no numbers of texts, because a text goes
  away when only a table that `collect` does not know names it.
- **The order in the store is not the order of the origins,** because a program that comes later can be the origin of an older one. So each loop over the graph takes its order from
  the entries, and not from the numbers of the programs.
- **A place comes with its definition.** The files have no keys of places. So a load takes the key of a definition from the program of its line. A definition that comes
  back without a line gets the key that it had in the newest program behind the commit. Otherwise, the next merge sees a definition that moved.
- **The parents of a commit come first.** One load reads the commit of a line before the commit that has this line. But when a child of a commit has the files that a line of this
  commit names, the parent still comes first, and the entry waits.
- **Two programs with equal files are one program for git,** such as those before and after a change that went back. An entry can then name the other one of the two. It has the
  same texts, but it can have other origins, so the next merge can start from another program.
- **Only the server in the language** has the file. The server in Julia refuses such a commit, as the plan says in its proposal 12.
- **Shown by:** [SavedOriginsTest.jl](../../test/SavedOriginsTest.jl), and the random comparison `git-merges`, where two servers that exchange four branches
  through git give the same answer to each merge as one server that has all four.

## 164. A tuple with names has the type of Julia

**Built** in part 6.3 of step 2 of the plan [the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples). **The owner** approved
the design of the part on 2026-12-22. The points here are decisions of the assistant, made with the code on 2026-12-23.

```julia
struct Style
    size::@NamedTuple{width::Int, height::Int}
    note::@NamedTuple{value}
end
function make_style(width::Int, value)
    return Style((; width, height = 4), (value = value,))
end
```

- **A tuple with names is its parts,** as a tuple without names ([decision 151](#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts)). The names are only in the type
  `NamedTuple{:width,:height,Tuple{Int,Int}}`, so a read of a part costs what a read of a field of a struct costs.
- **A type with a part of an open type is the type of the value.** In Julia, `@NamedTuple{a::Int}` is not below `@NamedTuple{a::Any}`, and a field of the second type converts `(a = 1,)` into a value whose
  `typeof` is the second type. So the compiler knows the type of each value of a written type, and `typeof` of it is a constant.
- **`(a = item,)` with `item::Any` has a type that only the run knows.** The checker gives it the type `NamedTuple{:a,<:Tuple{Any}}`, which says each type with these names whose parts are below `Tuple{Any}`.
  No program can write it. Rejected: the written type `@NamedTuple{a}` for it, because then `typeof` would give this type, and Julia gives `@NamedTuple{a::Int64}`.
- **Two tuples with names whose types do not join** have the type `NamedTuple` in one variable, as two functions have the type `Function`.
- **In a place of an open type,** the names are one part more: a symbol such as `:width,height` before the parts. The process has each symbol one time, so a comparison of the names is one comparison of two
  addresses, and the walk over the parts finds them as each other part. Rejected: a number for each list of names, because a program that runs for days meets always new lists, as in decision 151.
  Rejected: the names beside the program table, because `isa` and `===` then need a second place to look.
- **`NamedTuple` is a type that the compiler defines,** beside `Function`. Its slot is the number before each open tuple with names, and it is the abstract type above them. So `isa NamedTuple`, a method
  `f(options::NamedTuple)` and an array `NamedTuple[]` need no rule of their own.
- **The run finds a part by its name with one function of the machine,** which walks over the names of the tuple. It does so for `options.width` with `options::NamedTuple`, and for `getfield(size, name)` with
  a name that is a value. So a tuple of a known type becomes an open tuple first. Rejected: a comparison of the name with each name in the code, because it is more code for a rare read.
- **A name that no part has ends the run without a `catch`.** Julia throws a `FieldError`, whose field `type` is the type of the tuple. Only the run knows this type, and part 6.2 of the plan gives the language
  such types. Then the read throws a `FieldError` too. Rejected: a `FieldError` with the type `NamedTuple`, because a program can compare this field with the right type, and gets a wrong result.
- **The read of an [open use of a field](#53-an-open-use-of-a-field-keeps-its-name) gives `Any` when the value can be a tuple with names,** because a part can have each type
  ([decision 336](#336-a-read-of-a-field-gives-any-when-a-tuple-can-be-the-value)).
- **A field that the run finds can hold a tuple with names.** The run process reads it as an open tuple with the written types of the field. It writes one only when the names and all written types are those of
  the field, because it changes no value.
- **Shown by:** [NamedTupleTest.jl](../../test/NamedTupleTest.jl), which compares each form and each print with stock Julia.

## 165. The compiler changes a number where Julia does, and a comparison compares exact values

**Built** in step 4 of [the plan of the operations](../../plan/pending/an-operation-is-a-call-of-a-function.md#5-two-kinds-of-numbers) ([Type.gl](../../compiler/Type.gl),
[Subtype.gl](../../compiler/Subtype.gl), [Checker.gl](../../compiler/Checker.gl), [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [LlvmText.gl](../../compiler/LlvmText.gl)).
**The owner**, on 2026-12-22: Giulia converts two kinds of numbers as Julia does, and a number also converts when it goes into a place with a type, such as a field or an element. A `Bool` and a
`Char` convert too, which the owner approved with the correction C5 of the plan. The other points are proposals of the assistant in the work on the step.
[language.md](../package/compiler/language.md#two-kinds-of-numbers) has the rules.

- **The tree has no node for a change.** The checker gives each node its type, and the writer of the code and the summary compare the type of a value with the type of its place. `find_placed_type`
  is the one rule for all places, and `find_common_number_type` and `find_division_type` are the rules for two numbers. So the tree of a content stays equal to its text.
- **A comparison changes no number.** Two whole numbers become two numbers of 64 bits, or of 65 bits for a `UInt64` and a type with a sign. A whole number of up to 32 bits is exact in a `Float64`. For one of 64 bits, the nearest
  float decides, and when it is equal to the other float, the code changes it back and compares two whole numbers.
- **`rem` of two floats** calls the run process, as `^` does, because the instruction `frem` of LLVM is a call of the C library, and the code can hold no address.
- **A constructor changes a number last.** In Julia, the default constructor is a method for the types of the fields and another one for values of all types, and only the second one changes
  numbers. So the compiler asks for the change only when no method takes the values. A struct without a method of its own asks nothing: the code of the caller makes the value in place, also when a value
  has an open type that its field takes.
- **A call of a constructor that Julia finds ambiguous is an error at the edit.** Julia makes a value of a type below `AbstractChar` from one number or character, and one below `Number` from one character
  or a value of the type itself. The compiler has no such methods, so it refuses the call where no method of the struct wins against them, and it gives no other result than Julia.
- **`T[a, b]`** has the same rule for its values as each other place, so `Union{Nothing,Int}[1.0]` holds the `Int` 1. Only there, an address also becomes one of another type.
- **A change of a number is no call of a method.** So the write of a number into a field has no second method that an edit can change. For each other value that does not fit, [decision 281](#281-a-place-calls-a-method-of-convert-for-a-value-that-does-not-fit)
  has the call.
- **Rejected:** an error for an `Int` that meets a `UInt64`. It finds a mistake that Julia hides, and it refuses a program that Julia runs. The owner decided for Julia with this cost in view.
- **Cost:** a wrong type gives a wrong number and no error.
- **Shown by:** the comparison `numbers` of [run-comparisons.jl](../../test/run-comparisons.jl) with [NumberComparison.jl](../../test/NumberComparison.jl). It has 3,996 cases: each operation with each pair of
  types, and each place with each pair of types. On 2026-12-23, each case gave the bits, the type and the exception of stock Julia for 10,000 random pairs. Eight faults that were put into the
  compiler were all found. The random programs of [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl) mix the types of numbers in operations and places, and the rules that refuse a program are
  in [CheckerTest.gl](../../test/CheckerTest.gl).

## 166. A profile is a walk over the calls that wait, after each millisecond

**Built** in step 2 of [the plan of the profile](../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md) ([Samples.c](../../runtime/Samples.c), [ProfileRun.c](../../runtime/ProfileRun.c), [Profile.gl](../../server/Profile.gl)).
**The owner** chose a command of `giulia` for each program, and approved the entries of the C functions, on 2026-12-23. `giulia profile <branch> <function>` names the methods that need the time, and the calls that lead to them
([profile.md](../package/runtime/profile.md)).

```text
own of a method    = the time of the samples in which it is the innermost method of the program
with_calls         = the time of the samples in which it is in the list
```

- **The run process makes a sample with the table of the calls,** as it makes the list of a fault. So the code of a program is the same with and without a profile. **Rejected: frame pointers in the code,** because each call then costs more in each
  run. **Rejected: code that counts its own calls,** because it changes what it measures, most of all in small functions.
- **A C function gets an entry of the run process,** which keeps the stack pointer. The code gets the address of each C function from the machine, so the machine can give the address of the entry, and only a process with a
  profile does. It writes each entry when the program calls the function for the first time. **Rejected: 2,048 entries in the file `giulia`,** because they need 64 KB there. **Rejected: a word that the code writes before each call of C,** because each program then pays for it. **Rejected: a search through the stack for an address in the code.** An old address can lie
  in the frame of the C function, and the list then names a function that ended. Nothing in the list shows it.
- **The clock is the processor time of the thread.** **Rejected: a clock on the wall,** whose signal also comes while the program waits, and can end a wait of a C function too early.
- **A sample counts for the time since the last one,** also over the end of a run. **Rejected: 1 for each sample.** A late signal, and the end of each short run, would then lose time, and a function of less than 1 ms would have no sample.
- **The function runs again in a new copy of the process** until there are 1,000 samples. **Rejected: one run,** because a function of 5 ms then has 5 samples.
- **The answer folds a recursion.** Without this, each depth of a recursion has a list of its own, and no list is frequent.
- **The profile stores nothing** but the code that it compiled. **Rejected: a history of profiles.** The exact measures keep the numbers that must stay good ([decision 126](#126-a-measure-is-a-row-of-one-table-in-git-and-an-exact-row-keeps-its-record)).
- **Shown by:** [ProfileTest.jl](../../test/ProfileTest.jl), whose run process compares the list of a sample with the calls and the returns after each instruction, and [profile.jl](../../probe/profile.jl), which does it for the whole language program,
  compares the shares with `perf`, and measures the cost. The plan has the numbers.

## 167. A function keeps a set of restrictions, and a call that selects its method can rely on it

**Built in [Restriction.gl](../../compiler/Restriction.gl), [Cycle.gl](../../compiler/Cycle.gl) and [Selection.gl](../../compiler/Selection.gl)** by step 2 of
[a function keeps a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md). **That a function has a set and its method can have a larger one: the owner,
2026-12-22.** The form of the line is a proposal of the plan, which the owner approved. A set of a method ([decision 154](#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it))
says nothing about the methods that come later. So the compiler knows nothing about a call that selects its method when the program runs. The line of the function says it for all of them:

```julia
keeps(area, !outside_effect, ends)
```

- **The line is the definition of the function itself,** in the place of `function area end`, with one place in a group and with the comment of the function. The set is the side part `keeps` of
  its thing, as for a method. So a merge, `compare`, `uses`, a new name of a set and the store need no form of their own.
- **Each method keeps the words of its function and its own ones.** The error names what brought the word: "`ends` of `Algorithm`, which the function `area` keeps". An error in the line stands
  one time, at the line, and it blocks each method.
- **The call `select area(Shape)` has a yes for four words of the set:** `!outside_effect`, `!writes`, `same_result` and `ends`. The call itself is the step that breaks `exact_types`. It throws
  when no method fits, or when two fit without a winner, so it does not have `!throws`. It can put its result into a box, which is a new value, so it does not have `!makes`. And
  `keeps_nothing` and `fresh_result` are facts about objects ([decision 170](#170-a-summary-says-whether-the-result-of-a-call-is-new-and-whether-only-the-caller-has-it)): a caller needs to know
  which objects the result and the arguments hold, and a word does not say it.
- **A cycle of calls can go through such a call.** With `ends` in the set, the slot of the call is in the graph of the calls, and it calls each method that the run can select for the types of
  the call. So a method that comes back to its caller through the selection has an error, and no two methods rely on each other. Without `ends` in the set, the graph does not have the slot.
- **A new method runs the check of no caller again.** The caller reads the set and not the methods. It also looks for two methods without a winner, and this search is an answer of its own now,
  `ASK_SELECTION` of the slot of the call.
- **The rule looks at the default values of a method too,** because a call without these arguments runs them, and a call that selects its method can be such a call.
- **Rejected: the common facts of the methods that exist.** Then a new method changes the facts of callers that nobody edited, and the error stands far from its cause.
- **What it costs:** a method of a function without a set asks one input more. The machine code is the same with the line and without it.
- **Shown by:** "each method of a function keeps the set of the function, and so does each default value" and "a call that selects its method keeps the set of the function" in
  [CheckerTest.gl](../../test/CheckerTest.gl), "A new method of a function with a set" in [QuestionTest.gl](../../test/QuestionTest.gl), and the comparisons `questions` and `conditions`, with random sets of functions.

## 168. The call of a struct is a call of a function of the language, with the struct as its first value

**Built** in step 2 of [the plan of the two gaps](../../plan/pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md) ([Parser.gl](../../compiler/Parser.gl), [Reader.gl](../../compiler/Reader.gl),
[ClosureCheck.gl](../../compiler/ClosureCheck.gl), [Description.gl](../../compiler/Description.gl), [SelectionCode.gl](../../compiler/SelectionCode.gl)). **The owner** approved the plan with the form `(limit::AtLeast)(value)` on
2026-12-22. The model below is a proposal of the assistant in the work on the step. [language.md](../package/compiler/language.md#a-struct-that-is-a-function) has the rules.

- **`limit(5)` calls the function `::`, and `limit` is its first value.** Its slot is `::(AtLeast, Int)`. `function (limit::AtLeast)(value::Int)` is a method of `::`, as `function Base.length(stack::Stack)` is one of `length`
  ([decision 143](#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)). Julia has the same model: the called value is the first type in the signature of each method. So the
  selection, the default values, the keywords, the conditions, the facts, the copies of small methods, git and a merge need no rule for it.
- **A person sees `(::AtLeast)(Int)`,** in each answer and in each command. `::` is no name that a program can write.
- **The first type is one struct or one abstract type of the program.** So no edit changes what the call of a closure or of a function with a name means. Julia refuses `Any` and `Function` there too.
- **The description of a struct with such a method has a list of calls,** as that of a closure ([decision 142](#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)). A struct without one has the same
  description as before, so a program without this form has the same code.
- **An edit of such a method** checks this method, and compiles it with its entry `called ::(AtLeast, Any)`. The first method of a struct also compiles the description of this struct, and of no other one.
- **An error in such a method** blocks each function whose code has the description of the struct. No question leads from a description back to its callers. So the server in the language finds them in the answers about
  all functions of the program, but only while a method of the call of a struct can not run ([ShowAnswer.gl](../../server/ShowAnswer.gl)). In a program with 10,000 functions, an edit
  that gives such a method an error takes 135 ms, and 60 ms for a plain function. **Rejected:** a question for each description that a body uses. It
  adds work to each check of each program.
- **An instance** keeps the structs that a variable can hold in a place of an open type, beside the types of functions, because an update can change the calls of a value that is there already
  ([instance.md](../package/runtime/instance.md#an-update)).
- **A tuple type selects a method of a struct too** ([decision 323](#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows)). The code of `called ::(Reader, Any, Any)` compares the types in the tuple.
- **Rejected:** a slot `value AtLeast(Int)` with one list of methods for each struct. The call of a `Shape` must then find the methods of each struct below `Shape`, a type parameter of the struct has no place in the slot, and each part of the selection gets
  a second form. **Rejected:** the text `(::AtLeast)(Int)` as the slot in the compiler. Each function that reads a slot searches its first parenthesis.
- **Cost:** a new method of `::` asks again for each selection of a call of a struct, and for the list of calls of each struct. Their answers stay, so nothing else compiles.
- **Shown by:** [StructFunctionTest.jl](../../test/StructFunctionTest.jl), which compares a program with stock Julia; [OperationServerTest.jl](../../test/OperationServerTest.jl) for the commands in both servers and for the cost of an edit;
  [LoadTest.jl](../../test/LoadTest.jl) and [MergeTest.jl](../../test/MergeTest.jl) for git and two branches; and the random programs of [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl).

## 169. The tasks of a program share one thread, and have the order of Julia

> **Status:** a proposal of the assistant inside of the design that the owner approved on 2026-12-23 · **Read more:** [language.md](../package/compiler/language.md#tasks),
> [tasks.md](../package/runtime/tasks.md)

```julia
first = @async begin
    push!(log, "a")
    yield()
    push!(log, "c")
end
push!(log, "b")                      # with `wait(first)` after it, the log is always b, a, c
```

- **The tasks that can run stand in one line, and only a wait or an end continues the next one.** This is what stock Julia does with one thread, so a test compares the exact order of two programs and not only
  their results. A task needs no lock around a step without a wait. **Rejected: a task gives way at a check after some time.** Then the order depends on the speed of the machine, and a test does not give the same
  result each time.
- **`Base.Condition` is a list in the run process,** and not a struct of the library. A stop takes a task out of the list in which it waits. With a list in the library, an `unlock` could wake a task that a stop
  already took, and then no other task gets the lock. Locks, channels and events are code of the language on this one type.
- **A task is an object, and its stack counts only while the object lives.** So a task that waits for something that nobody can give goes away, as in Julia. **Rejected: each stack keeps its values until the end of
  the run,** because a program with many lost tasks then needs memory for each of them.
- **The run ends when each task waits.** Stock Julia hangs. A test that hangs would end only at its time limit, with a reason that does not name the cause. No `catch` takes it, because the line is empty and no
  task can go on.
- **A task keeps the declarations of the method that makes it.** So `!outside_effect` holds for all that a method starts, also after the method ended. It does not keep the measures: a task is no part of the
  recursion of its maker.
- **The language has only what a list of tasks needs,** and the library has the rest. `Base.isempty(condition)` and `Base._wait2(task, waiter)` are in the language, because no code outside of the run process can answer
  the first one, and the second one makes a task wait before it runs. **Rejected: a count of the waiting tasks in each lock,** because a stop changes the list without the lock, and then another task gets the lock than in Julia.
- **The compiler knows the functions of the tasks,** because a wait lets other code run. So the facts of a method name the wait as their cause. **Rejected: C functions with a declaration,** because no declaration
  says that other tasks run.
- **A task keeps an object, as C does.** The line of the tasks that can run holds a task that no argument reaches, and a task holds the value that a `schedule` or a `notify` gives it. So `keeps_nothing` is a no for a
  method that starts or wakes a task, and the result of `@async` is not fresh. A wait counts as a step that makes values, because the other tasks run in it. **Rejected: an unknown,** because the step that gives
  the value away is known.
- **The report of a failed test compares a call also where it gives way to another task,** because that task sees what the call did until then. The tasks that can run, with the values that they get, are a part of
  this comparison. **Rejected: only the end of a call counts,** because a value that another task took out in the meantime is no longer there at the end, and the report would then name no function.
- **When each task waits, the answer of a test has the calls of each task,** at most of 20 tasks. The reason alone does not say who waits for whom. **Rejected: the same list for `giulia run`, an instance and an
  executable,** because an agent finds such a fault with a test.
- **What differs from stock Julia:** `$` in an `@async`, `@lock`, `@sync` and `@spawn` are errors with a message, and a block without `return` gives no value.
- **Shown by:** [TaskTest.jl](../../test/TaskTest.jl) and [TaskLibraryTest.jl](../../test/TaskLibraryTest.jl), with random programs in the order of stock Julia, also with a search at each check, and the comparison
  `tasks` ([TaskComparison.jl](../../test/TaskComparison.jl)) with random texts of programs and with the reports of random edits.

## 170. A summary says whether the result of a call is new, and whether only the caller has it

**Built in [Summary.gl](../../compiler/Summary.gl) and [FactsAnswer.gl](../../server/FactsAnswer.gl)** by step 8 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **The fact, and that no declaration gives it: the owner, 2026-12-19. The rest: a
proposal.** A caller can free the result of a call only when it has the only reference to it.

```julia
function copy_items(items::Vector{Int})::Vector{Int}          # fresh
    return copy(items)
end

function add_item!(list::List, name::String)::Item            # not fresh: `list` holds the item too
    item = Item(name)
    push!(list.items, item)
    return item
end

function get_name(kind::Int)::String                          # not fresh: each call gives the same written text
    return "item"
end
```

- **The fact is about each object that the place of the result refers to.** A tuple and a struct that can not change lie in their place, so they stand for their parts: `(copy(items), 1)` is fresh, and
  `(items, 1)` is not. In a place of an open type, such a value lies in a box, and the box is then the object. **Rejected: the fact about the tuple alone.** It is always a yes, and says nothing
  about the arrays in it.
- **What an object of the result holds is no part of the fact.** "Keeps nothing" says it ([decision 160](#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument)). So a
  copy of a list of old items is fresh.
- **A result that is no object is a yes,** because the caller has nothing to free. So `Union{Item,Nothing}` can be fresh.
- **A no has a step that shows it:** the result can be an object from before the call or a part of the program, or something that lives after the call can hold it: an argument, C, or another object of
  the result. A value that a `catch` gets can be each object of the method, because the steps do not follow a thrown value.
- **An unknown says that the compiler can not tell two values apart.** One step of a loop makes many nodes, and they are one object of the summary. So the summary can not say whether a node holds itself
  or an earlier one. `(items, items)` is unknown too: one step can give two arrays or one array two times. **Rejected: a no,** because the values can be different ones in the run.
- **The new values of a call are three objects:** the result, the new values in it when it is a part of its place, and all others. The summary of the called method says which of them the call needs, so
  most calls have none or one. **Rejected: one object for all,** because then the result of each call that makes two values could hold itself, and no caller could be fresh. A caller can not tell the
  values that a call puts into an argument from those in its result, so about ten methods of the parser of the compiler get a careful no.
- **No declaration gives the fact, and no fact of a declaration leads to a yes.** `declares(fresh_result)` is an error, and `keeps(fresh_result)` asks the compiler to show it. When the summary of a called method comes from `declares(!writes)`, each new value
  that the call reaches is unknown. A wrong declaration can stop a run at level 2, but it must never free a value that lives.
- **Shown by:** "a result is fresh when each object that it gives is new, and when nothing else holds one of them" in [QuestionTest.jl](../../test/QuestionTest.jl), and `explain --facts` in
  [NewServerTest.jl](../../test/NewServerTest.jl). In the comparison `language`, stock Julia checks each fresh result after its call: no object of it is an old one or a written text, and no object that
  the arguments and the result reach holds it ([KeptObjects.jl](../../test/KeptObjects.jl)).

## 171. A small build leaves out the names for a debugger

**Built in [Build.gl](../../server/Build.gl)** for [section 21](../../plan/pending/a-program-becomes-an-executable.md#21-a-study-of-the-size-of-an-executable) of the plan
of the executables. **That an option makes the file smaller and gives up the help for a debugger: the owner, 2026-12-23,** for release versions. **The way: a
proposal.** `giulia build <branch> <function> <file> --small` writes the same file without the names of the C functions of the run process:

```
giulia build main 'give_zero()' zero              151,643 bytes, with the names
giulia build main 'give_zero()' zero --small      135,259 bytes
```

- **The build cuts its own copy of the run process.** A start of the file loads only the sections of the code and of its data, and the linker puts them before the others. So the
  copy ends with the last of them, and with their names and headers. **Rejected: a second run process inside `giulia`,** linked with `--strip-all`, because `giulia` then gets 133 kB
  larger. **Rejected: the command `strip` after the build,** because it removes the program.
- **The headers of the sections stay.** Without them, the file runs too, but `gdb` stops with an internal error when it opens the file. They need 2 kB, and most files have
  room for them before the page where the code starts.
- **The default keeps the names.** A person who looks at a crash in C with a debugger, or at the time of a run with a profiler, reads them. The names of the program of
  the build, which the lines at the end of a run show, are in both files.
- **No executable has the tables for a walk of the stack,** with or without `--small`: `compile.sh` gives `cc` the options `-fno-asynchronous-unwind-tables` and `-fno-unwind-tables`. **The owner** decided it on 2026-12-29, when the threads of
  [a long search](#293-a-long-search-uses-many-threads) made each executable 3 to 5 % larger. The tables need 37 kB of the smallest executable, which has 331,867 bytes without them and 368,731 with them. Only an outside debugger or profiler reads
  them. `giulia profile` and the report of a fault find the callers with data of their own. **Cost:** `gdb` and `perf` still show the function that runs, but they can lose the callers of a C function.
  `sh runtime/compile.sh giulia -fasynchronous-unwind-tables` gives the tables back, in `giulia` and in each executable that it builds. **Rejected: an option of `giulia build`,** because the tables are inside the run process that `giulia`
  carries, so `giulia` would carry it two times.
- **Cost:** `gdb` shows `?? ()` in the place of each C function of the run process, such as `enter_function ()`.
- **Shown by:** "a build with --small leaves out the names for a debugger, and its file runs as the one without it" in [BuildTest.jl](../../test/BuildTest.jl), and the
  row "the size of a file that only gives a number, with `--small`" of [record.tsv](../../measure/record.tsv).

## 172. The run process computes an operation with open types

**Built** in step 5 of [the plan of the operations](../../plan/pending/an-operation-is-a-call-of-a-function.md#6-an-operation-with-a-value-of-an-open-type) ([OpenOperation.gl](../../compiler/OpenOperation.gl),
[SelectionCode.gl](../../compiler/SelectionCode.gl), [Checker.gl](../../compiler/Checker.gl), [OpenOperation.h](../../runtime/OpenOperation.h)). **The owner** approved section 6 of the plan with its
corrections. The other points are proposals of the assistant in the work on the step. [language.md](../package/compiler/language.md#operations-with-open-types) has the rules.

- **`a + b` with an open value calls the slot `select +(Any, Int)`,** as each other call with such a value ([decision 106](#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)).
  So the summary, the record of a test, the warnings and the obstacles know such an operation already.
- **The code of the slot has up to four ways.** Two values of the type `Int` have their instructions in the slot. Then the run process computes the operation, when no value has a type of the program.
  Then the table of selections gives the own method. When no method wins, the run process gives the exception of Julia. A slot whose places can hold no value of the program has no third way, and one
  whose places can hold only values of the program has no second way.
- **One function of the run process does each operation for all types:** it reads the kind of a value in the description of its type. The compiler writes the types that a result can have into the code
  as a list of type numbers, because a run process has no type that the program does not reach.
- **The trees of the language stay in the language.** `a < b` of two structs is `isless(a, b)`, and `==` of two arrays compares each pair of elements, which can call an own method. So the run
  process gives these values back to the code, which calls a tree such as `language ==(Any, Any)`.
- **The run ends where Julia has a method and Giulia has none** (P2), and no `catch` takes this end. A `MethodError` in its place would make a program run on with another result than in Julia.
- **A changed place asks the run process** only when the value has another type than the place, so a value that fits costs one test in the code.
- **A struct with own methods has the default constructor a second time,** as `new Row(Any, Any)`, the last method of its block. It changes the numbers. A struct with type parameters has only one.
- **A function of the language is a value** of the type `typeof(length)`. The entry of its call, `called length(Any)`, calls `select length(Any)`.
- **Rejected:** a slot of code for each list of exact types that a run meets. It is faster for a loop, and it makes a compilation in the middle of a run.
- **Rejected:** the operations as trees in the language, with a test for each pair of types. The tree of `+` has 100 pairs, and each edit of the language text would compile it again.
- **Cost:** a wrong type shows only when the test runs, and an operation with open types needs a call. The plan has the measures.
- **Shown by:** the comparison `operations` with [OperationComparison.jl](../../test/OperationComparison.jl), which gives each operation each pair of 45 values and compares the result, its type and
  its exception with stock Julia, by [OpenOperationTest.jl](../../test/OpenOperationTest.jl) with a part of these pairs, and by the
  random programs of [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl), which use operations with open types.

## 173. A print is an effect of a method, and not of a test

**Built** in step 3 of [a program prints values and reads numbers](../../plan/done/a-program-prints-values-and-reads-numbers.md) ([Summary.gl](../../compiler/Summary.gl),
[LlvmOperation.gl](../../compiler/LlvmOperation.gl), [Machine.c](../../runtime/Machine.c), [Output.c](../../runtime/Output.c), [ProgramOutput.gl](../../server/ProgramOutput.gl)).
**The owner** approved the proposals P2 to P6 of the plan on 2026-12-22: the values of a print are those of a text, a test can print without a statement, each call writes at once, and only
`evaluate` and `explain` show the output. For an executable, [decision 182](#182-an-executable-keeps-its-output-in-the-buffer-of-the-c-library) replaces "each call writes at once". The other points are proposals of the assistant in the work on the step. [language.md](../package/compiler/language.md#a-print) has the rules.

- **One more value of a fact.** `FACT_ONLY_PRINTS` is a no of `!outside_effect` and of `same_result` that only a print makes. The check of a test reads it, and each other rule reads it as a no. A
  C function in the same method gives the no of before, which is stronger. So the error of a test names the C function, also when the test prints first.
- **`same_result` gets the value too,** because each method with a yes of `same_result` has the yes of `!outside_effect`. A caller can then leave out no call that prints.
- **An unknown hides no print.** When the compiler can not say what a call reaches and another step prints, the fact is `FACT_ONLY_PRINTS`. At level 2, the run finds the C function.
- **At level 2, the word of a test is below 0.** The word `active_declaration` says which declaration is active. A C function and `unsafe_store!` stop the run at each word but 0, and a print only
  at a word above 0. The word of a method stays when it calls a test, so a test in it can not print.
- **The run process makes the text in one piece** and gives it to a function that each process names. No text goes through the standard output of a process that answers there.
- **The text of a request lies in shared memory,** so the answer of a request that crashed has it. The first 5,050 and the last 4,950 bytes stay, so a request can print without end.
- **`explain` runs a test that can print to its end,** after the report is complete. Else the text would end at the place where the comparison stopped.
- **An error of the output ends an executable** with a reason, and no `catch` takes it. A full disk is no fault of the program, and `IOError` does not exist before
  [the plan of the files](../../plan/pending/a-program-has-tasks-files-and-processes.md).
- **A test that declares `outside_effect` and only prints gets a warning,** as each `declares` that the compiler does not need.
- **Rejected:** a print as an effect also in a test, and no effect at all. [The plan](../../plan/done/a-program-prints-values-and-reads-numbers.md#2-what-is-decided) has the reasons.
- **Cost:** two names of the language, one entry of the machine, and 10 kB of memory for each instance. A program with an own function `print` or `println` gets an error with this version of
  Giulia, and a `rename` of the function repairs it.
- **Shown by:** [PrintTest.jl](../../test/PrintTest.jl), which has a test for each place of the text and each kind of method, and compares an executable with stock Julia. The random programs of
  [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl) print: the comparison `executables` compares the output of a file with that of stock Julia, and `instances` the field `output`.

## 174. A call gives a method with type parameters exact types, and the compiler makes the code for them

**Built** in part 2 of step 4 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#the-steps-of-part-2)
([BracesType.gl](../../compiler/BracesType.gl), [TypeMatch.gl](../../compiler/TypeMatch.gl), [GeneralCheck.gl](../../compiler/GeneralCheck.gl), [Stop.gl](../../compiler/Stop.gl),
[ExactMessage.gl](../../compiler/ExactMessage.gl)). The owner approved the design of the step on 2026-12-22, and decided on 2026-12-23 that the methods of a type in braces are in this part. **Decisions of the
assistant** in the work: the points below. [language.md](../package/compiler/language.md#type-parameters) has the rules.

- **A type with braces and an exact code are made things,** as a closure is. The tree of `Box{Int}` is the tree of `Box` with `Int` in the place of `T`, and the tree of `f(Vector) where {Int}` is that of the
  method. So the layout, the checker and the code for LLVM see only trees without type parameters.
- **A type parameter of a call gets its type as in Julia,** and a method is compared with another one by the calls that it accepts: one accepts fewer calls when each call with unknown types that fits it also fits
  the other one.
- **The definition has a check of its own, with unknown types.** So an agent reads an error at the edit of the method, also when nothing calls it. The check says only what holds for each type.
- **A place where the types of an exact code do not fit is a stop, and no error.** Julia compiles such a code too, and throws at the place. An error would refuse a program that Julia runs. Each
  definition that leads to the stop gets a warning, which says each step of the way.
- **The errors and the warnings of an exact code do not wait for the repair of another definition.** After the first call of a definition with an error, the check of a function asks for no result type,
  and such a function has no code. So nothing would ask for the exact codes that only such a function calls. The answer about a function names each slot that it calls, and the server asks for the answers of
  those that the compiler makes a tree for (`answer_made_slots!` in [StoreWrite.gl](../../server/StoreWrite.gl)).
- **A function as a value needs its general code only when a call can reach it.** The value must get into an open place, such as a field of the type `Any`, also inside another value or as the result of a
  function that gets there. Then the code of a slot without a tree leads to the general code: `type Holder`, `type Typeof {f}`, `called f(Any)`. `make() = f` alone needs no code of `f`, and an
  error there blocks nothing.
- **A check asks for the errors behind a call that the run selects, and not for the code of the call.** The server asks for the code of the types, because it names the calls of their values, and for the
  result type of `select f(T)`, which asks each method that can fit. The result type of `iterate` of an `Any`, of an open use of a property and of `propertynames` is `Any` without such a question. So the
  server itself asks there for the result type of each own method that can fit. It asks which methods fit one time for each type, because the name of a property selects no method. The code of
  `select f(T)`, and of the block and the entries behind it, waits for the first run that needs it. **Rejected:** this question for each type and each name. In a program of 23 MB with 1,380 own methods
  of `getproperty`, the first check then needs 40 % more instructions. **Rejected:** the code of each such slot at each edit. In a JSON editor with 3.4 MB of text, the first check then writes 16 % more answers into the store, and in a program of 23 MB it takes 30 % more time. The walk can
  find more slots than the program needs, but no error of a slot that the program needs can be missing.
- **An error counts only when a definition of now needs its slot** (`is_needed_slot` in [NeededSlots.gl](../../compiler/NeededSlots.gl)). An edit can leave an older code in the store. The search follows the
  called slots of each definition, as the server in Julia does (`get_made_slots`). The list of the errors and the count of the blocked functions use the same slots, so an answer that counts a blocked function
  names an error.
- **Two short questions stand before this search, and none of them changes its answer.** The search looks at each function: it takes 4 to 17 s in the complete editor with 184,361 functions. The first question is
  whether a caller still names the slot in its answer, also through a call that selects its method in the run. The second is whether each call of the slot has the error itself, as for `spread draw(Tuple)` when `draw` needs a keyword. Then no answer names the slot.
  [EditErrorsTest.gl](../../test/EditErrorsTest.gl) compares random edits with the search alone.
- **The list of the errors asks only about code with an error** (`list_error_faults`). Code that waits for a function with an error has none of its own, and an edit with one wrong call can stop a lot of such code.
- **Rejected: a caller that only read the result type of the slot shows that the program needs it.** A check can read this type and then drop the call. An older version then decides whether an error counts.
- **Rejected: a search from the changed answers of an edit alone.** In the complete editor, an edit of a function that many functions call reaches 98,394 slots, and it takes more than 5 s.
- **Rejected: each use of a function as a value needs its general code.** A test that can run is then blocked.
- **A stop "not in the language yet" can not be caught.** Else a program could take another way than in Julia, and nobody would see it. An executable throws an exception there ([decision 317](#317-a-missing-form-is-an-exception-in-an-executable)).
- **A tuple with too few parts is such a place.** The stop for `a, b = value` holds the assignment `a, _ = value`, so `a` gets its part before the `BoundsError`, as in Julia. A loop over `()` is no such place: it is code
  that never runs, because Julia runs it zero times.
- **The called type of `Box{Int}(3)` is one more value of the call.** So the match and the comparison of two methods need no other rule for a method of a type in braces, and the default constructor is one of the
  methods.
- **Two methods that accept the same calls are an error,** also when their slots are different. Julia keeps only the later one. The slots can have type parameters, or two texts of the same types, such as
  `f(Name)` and `f(Int)` for `const Name = Int`. The error pays the cost that
  [decision 150](#150-a-type-parameter-is-a-part-of-its-definition-and-a-type-with-braces-is-one-name) names.
- **A union in braces with a member below another one is an error,** and the message has the type to write. Julia makes one type of `Vector{Union{Item,Label}}` and `Vector{Item}`, and the compiler compares two
  types in braces by their texts.
- **Rejected:** a tree with type parameters in each later step, with the types beside it. The layout, the description, the checker and the writer of the code would each need a second form of the rules.
- **Rejected:** a check of the exact codes only. A method that nothing calls would then have no check, and one fault would give one error for each type.
- **Rejected:** a new type for each such union, as another type than in Julia. A value of the one would then not fit a place of the other, and the message would not say why.
- **Cost:** a method has one code for each list of types that a call gives, so more code to make and to keep. A call with a value of an open type waits for
  part 3, with the general code.
- **A call above 8 types inside each other stops the run,** because a method that calls itself with `Box(x)` else gives codes without an end. **The owner** set the 8 on 2026-12-25. The deepest written type of the JSON editor,
  `Dict{Symbol,Vector{Tuple{Float64,Vector{NTuple{4,Int}}}}}`, has 6, and `keys` of a dictionary of such dictionaries makes a type with 8. A method that calls itself with one larger type has 8 codes. With two such calls it has 255,
  which need 1.1 to 1.7 s with their machine code. With three it has 3,280, and an edit with it needs about 32 s (fault 169). With two arguments and four such calls it has 65,025, and the process of the request ends without memory.
  The store and the branch stay as they were. No program comes near this: in the key press program of the editor, a method has at most 27 exact codes. **The owner** accepted it on 2026-12-26.
  **Rejected:** a limit for the count of the codes of a method, or the depth of the types in the fields of the program. An edit at another place then changes which calls are right. **Rejected:** the limit 5 only for a method that
  calls itself directly, because two methods that call each other pass around it.
- **Shown by:** [TypeParameterTest.jl](../../test/TypeParameterTest.jl) and the random comparison `type-parameters`, which compare random types, selections, constructors and equal methods with stock Julia, [StopTest.jl](../../test/StopTest.jl) for the
  stops and the warnings, [TypeParameterServerTest.jl](../../test/TypeParameterServerTest.jl) for the answers of both servers, and the random programs of
  [RandomTypeParameter.jl](../../test/RandomTypeParameter.jl).

## 175. A run at level 2 checks the condition of a struct where a method ends or calls

**The owner** decided the form and the word on 2026-12-23: `maintains(List, list -> list.count <= length(list.items))` is a definition of its own beside the struct. The owner also decided that a run stops
when a method gives a value with a broken condition to another method. All other points below are choices of the assistant inside [the plan of the facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md), step 9.

```julia
function add!(list::List, item::Int)
    list.count = list.count + 1          # the condition is broken here, and only this method can see it
    push!(list.items, item)              # and it is true again
    return list.count                    # the check runs here
end
```

- **The end of a method checks each value that a step of the method can break,** and a call that makes a value checks it at once. The fault names the method, the condition and the value:
  `` `drop!(List)` broke `list.count <= length(list.items)` of `List`, with list = List([1], 2) ``. **Rejected: a check after each step,** because `push!` and the new count are two steps.
- **A method gives no value with a broken condition to another method,** until a `catch` takes the error about this value. So a method can rely on the condition of each value that it gets in a run without such a
  `catch`, and a later proof can use it. The run checks the values that the method can have broken before each call whose arguments can hold one. A value that lies inside an argument counts too, as the list in
  `show(program)`. **Rejected: only a value that is the argument itself.** Then the called method could reach a broken list through its program.
- **The method that broke the value gets the fault, and only when it gives this value.** It can call a method with another list while the condition is broken, or with the array `list.items` alone.
- **A `ConditionError` can hold a broken value,** because it names it. So a `catch` can give the exception to a method that describes it, and the check does not look into this exception.
- **The condition is the method `maintains(List)`** of a function of the language, as `length(Stack)` is for `length(stack)`. So the store, the merge and the names need no new form, and an edit of the
  condition does not change the struct. **Rejected: a part of the struct.** Then each reader of a struct reads again after an edit of the condition.
- **The condition reads only what its value holds:** its fields and the arrays in them. A condition about another object is an error, because a method can change this object without the list.
- **The values wait in a list of the run,** which has the address of the frame of the method for each one. A loop can touch many lists, one after another, and all of them must keep the condition only at
  the end. **Rejected: a hidden variable for each step,** which holds one value.
- **A step through a field that the run finds counts too,** as `value.count = 5` with `value::Any`: the code asks for each struct with a condition about `count` whether the value is one. **Rejected: no check for
  such a use.** Then a method with `Any` could break the condition, and a later proof could not use it.
- **An operation of the language on a value of an open type counts as the same operation on a typed value.** So `push!(value.items, 1)` with `value::Any` is a step that changes the array, and `push!(lists, list)` with
  `lists::Any` gives the list to no method, unless the program has a method of `push!` that can take the values. A comparison such as `a < b` counts as a call each time, because it can call a method of `isless`.
- **A call that gets an array and only reads it causes no check.** The facts of the called method say so. **Rejected: a check after each such call.** It costs a run of the condition for each read, and
  it gives the fault to a method that changed nothing. About a call whose method the run selects, the facts say nothing, so
  there each call that gets an array of the value causes a check, unless the set of the called function has `!writes`, as in `keeps(measure, !writes)`.
- **A `catch` checks what the methods that the exception left have touched,** because the program can still use these values. So a `catch` around such a call can throw a `ConditionError`, and the facts of the
  method say so. An exception that leaves the program needs no check.
- **A `catch` ends the error about its value.** The run names a broken value one time and says nothing more about it, at no call and at no end of a method, until a method changes it again. This holds for each
  method that waits, so the error names only the method that broke the value. **The owner** approved on 2026-12-24 that the rule follows the run here. **Rejected: a second stop** when the method gives the value away
  or ends. A program that takes the error on purpose, such as a test, could then not go on without a repair of the value. A later proof must treat each `catch` that can take such an error as a place where the
  condition can be false.
- **After such a `catch`, a change through an array that a variable got before does not count.** The list has the value from the read of the array, and the `catch` takes it out. **Rejected: to keep the entry of a
  read.** Then a method that changed the array rightly before the call gets the error of the called method. **Rejected: a number of the content at the `catch`.** It needs a walk through the value at each such
  error.
- **Each task has its own list of these values.** So the error of a task ends no check in another one. When an exception leaves the function of a task, the run checks the list as a `catch` does, because another
  task can still use the values. So the `ConditionError` stands in the place of the exception of the task.
- **A wait checks nothing, and the start of a task neither.** So another task can read a value while its condition is false. **Rejected: a check at each wait.** The run does not know which values another task has, so it would
  stop a correct program that waits with a value of its own. **Rejected: a check at `@async`.** The task runs later, and the condition can be true again then. A later proof must treat each wait as a place where another task can read the value.
- **A check is a test and no proof.** The compiler does not follow an array that another method gives as its result, nor one that a tuple in a variable, a closure or another struct holds.
- **Stock Julia does not check it,** and at the levels 1 and 0 there is no check. The code of a program is then the same as without the `maintains`.
- **Shown by:** [StructCheckTest.jl](../../test/StructCheckTest.jl), with a search for free memory at each value and at each check of the code, and with tasks that wait between two steps, and "the steps that can break the condition of a struct" in
  [NewServerTest.jl](../../test/NewServerTest.jl).

## 176. The run process reads a number from a text as Julia does

**Built** in step 4 of [a program prints values and reads numbers](../../plan/done/a-program-prints-values-and-reads-numbers.md) ([NumberText.c](../../runtime/NumberText.c),
[Checker.gl](../../compiler/Checker.gl), [LlvmOperation.gl](../../compiler/LlvmOperation.gl)).
**The owner** approved the proposal P7 of the plan on 2026-12-22, that `parse` takes a written type of numbers and no `base`, and added `tryparse`. The other points are proposals of the
assistant in the work on the step. [language.md](../package/compiler/language.md#a-number-from-a-text) has the rules.

- **One function in C reads all ten types.** The code of a call gives it the kind and the count of the bits. So a new call adds few instructions to a program.
- **The rules and the messages are those of `base/parse.jl`,** byte by byte, because a program can read the field `msg`. A test compares about 10,100 texts for each type with stock Julia.
- **The message is the reason of the run.** An exception of `parse` that no `catch` takes ends a run with `invalid base 10 digit 'x' in "3x"`, and not with the print of the exception. The
  run process knows such a message by its start, so the rule holds after a second throw too. An `ArgumentError` of the program with the same start gets this reason too.
- **`tryparse` has the type `Union{Nothing,T}`,** as in Julia. Its number gets a box, so a method that declares `!makes` can not call it.
- **A short number has a short way.** The first code read a digit in each step and gave each float to `strtod_l`. It took 1.8 to 4.1 times the time of Julia, and the limit of the plan is 1.5. Julia
  reads eight digits in one step, and takes a float from one product with a power of five. The run process does the same, with the table that the print of a float has. So the read needs no
  table of its own.
- **The C library reads what the short way can not decide:** a float with more than 19 digits, one with a form such as `0x1p3` or `inf`, one near the largest and the smallest floats, and one whose
  last bit needs more than 64 bits of the power of five.
- **Rejected:** functions of the library in the language, because an argument that is a type waits for the type parameters. A table of all powers of five with 128 bits, as in Julia: 10 kB for the
  one text in 11 that the short way now gives to the C library.
- **Cost:** three names of the language, one entry of the machine, two faults, and more bytes in the small run process of each executable
  ([the plan](../../plan/done/a-program-prints-values-and-reads-numbers.md#7-the-measures) has the number). The first float that needs a power of five makes the table, in about 2 ms.
  A program with an own function `parse` or `tryparse` gets an error with this version of Giulia, and a `rename` of the function repairs it.
- **Shown by:** [NumberTextTest.jl](../../test/NumberTextTest.jl). It also builds [the towers of Hanoi](../../example/hanoi.gl) and compares the output for 1 to 10 disks with that of stock Julia.
  The random programs of the comparisons call `parse` and `tryparse`, and the comparison `conditions` has a method that throws an `OverflowError`.

## 177. A comparison with one value and the opposite of a function are calls of methods of the program

**Built** in step 3 of [a struct is a function, and a list drops its first item](../../plan/pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md) ([Reader.gl](../../compiler/Reader.gl),
[Checker.gl](../../compiler/Checker.gl), [OpenOperation.gl](../../compiler/OpenOperation.gl), [Printer.gl](../../compiler/Printer.gl)). **The owner** approved the proposals P2 and P3 of the plan on 2026-12-22: `==(x)` is a call
of a method of the library, and the rule for the own methods of an operation gets two additions. The other points are proposals of the assistant in the work on the step.
[language.md](../package/compiler/language.md#a-comparison-with-one-value-and-the-opposite-of-a-function) has the forms.

- **`==(x)` calls a method with one argument,** which the program or its library writes, and so do `isequal(x)` and `in(items)`. The method can take each type. The language gives the call no meaning, so the rule of
  [decision 143](#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs) still holds: no edit changes what a call with only types of the language means.
- **`Function` counts as a type of the program,** so a program can write `Base.:!(test::Function)`. Each function that is a value comes from a program, and the language has only the comparison `===` for two of them. A method of
  the call of a value still takes no `Function`, because it would change what each call of a closure means.
- **A call of a comparison with one value selects as a call of a function of the program.** So its table gets the methods for values of all types, and the record of a test has a row for it also when no value has a type of
  the program. An edit of the method for `Int` runs only the tests that called it with an `Int`.
- **Without a method, the message names both ways out:** the method, and the closure `x -> x == value`. It does not name the library, because a program can not see yet whether it has one.
- **At run time, the call without a method ends the run** as each operation that only Julia has, and no `catch` takes it. A `MethodError` would send the program another way than in Julia.
- **The printer puts parentheses** around such a call directly behind `!`, `-` and the `:` of a range. Julia reads `!==(x)` as the operator `!==` and refuses `a:==(x)`, `a:<(x)` and `a:>(x)`, and the reader refuses them too. It reads `-==(x)`, which gets the same form.
- **Rejected:** a type that only the compiler knows, for the result of `==(x)`. It needs a rule in each part of the system, and a struct that is a function needs none.
- **Cost:** `<(a)` was an error of the reader, and it is one of the checker now. A program can write a method such as `length(::Function)`, which also takes the structs below `Function` of others. This is as in Julia.
- **Shown by:** [ShortFormTest.jl](../../test/ShortFormTest.jl), which compares the methods of the library, as text without type parameters, with those of stock Julia; the texts in
  [ReaderComparisonTest.jl](../../test/ReaderComparisonTest.jl) and [PrinterTest.gl](../../test/PrinterTest.gl); the edits in [OperationServerTest.jl](../../test/OperationServerTest.jl); and the comparisons `operations` and `language`,
  which have own comparisons with one value and own operations on functions.

## 178. A branch says what its tests must show, and a program is a candidate until then

**Built in [server/BranchRule.gl](../../server/BranchRule.gl). That a branch can have the setting `tests` with the values `no-worse` and `all-pass`: the owner, with the approval of
[the plan](../../plan/pending/a-team-has-a-common-program.md), 2026-12-22. All that follows here: choices of the assistant.** With the setting, a request writes its new program,
runs the tests, and only then moves the branch ([server.md](../package/server/server.md#a-branch-whose-tests-must-pass)).

- **Why:** a common program with a broken test stops each member who merges it. Without the setting, the answer names the broken test, but the branch has the program already.
- **A candidate is a program with a row in `kept`,** and no branch has it. So `collect` needs no new rule, and an older server keeps the program too. The row names the branch, so the next
  request with the lock of this branch deletes what a crash left. **Rejected:** a table of its own, which would say the same as the row.
- **The tests run with the lock of the branch, and without the lock of the store.** So all other branches go on, and each request that moves this branch waits. **Rejected:** tests without the
  lock, and a second look at the branch after them. Then a long run of tests loses against many short edits, and never ends.
- **`no-worse` compares two runs of now.** A test that does not pass runs again in the program before, also when it has a kept result there. A test near its limit of time can pass at a quiet moment, and
  it would then refuse a good edit beside other work.
- **A test is the same one when its function is the same thing,** so a rename makes no new test. A new test must pass. A test that goes away stops nothing, but the answer and the text of the commit
  name it, because it is the way to come around the setting.
- **Each command that moves the branch runs the tests,** also `move` and each `rename`, whose answers have no results or seldom have them without the setting. A rename can make a function a test.
- **A fault in the process of the tests refuses the move,** because nobody knows then whether the setting holds.
- **Cost:** a request that is refused leaves its program in the store until the next `collect`. A branch without the setting pays nothing.
- **Shown by:** [BranchRuleTest.jl](../../test/BranchRuleTest.jl), and the kind `git-moves` of [run-comparisons.jl](../../test/run-comparisons.jl), whose model knows for each move whether the
  setting holds.

## 179. The compiler knows a `Ref` by its name and its form

**Built** in step 4 of [the plan of the window](../../plan/done/a-program-opens-a-window.md) ([reference.gl](../../library/library/reference.gl), [CFunction.gl](../../compiler/CFunction.gl)).
**The owner** decided on 2026-12-24 that the compiler knows a `Ref` by its name and its form. The other points are choices of the assistant.

- **`Ref` is a struct of the library,** with one field and three methods, and no type of the compiler. The type parameters give all that it needs, so a program without the library pays nothing.
  **Rejected: a type of the compiler,** which proposal 6 of the plan was. It needs a rule in the reader, the checker, the machine code and the printer for what 15 lines of the language do.
- **The call of C is one rule:** a `Ref{S}` goes where C needs a `Ptr{S}` or a `Ptr{Cvoid}`, when C can have an `S` in its memory. This is what Julia takes, without the types whose values are addresses
  of the memory of Julia, such as `Ref{Any}` and `Ref{String}`.
- **How the compiler knows it:** a `mutable struct` with the shown name `Ref`, one type parameter, and one field of the type of this parameter. So the address of the object is that of the value,
  and a rename gives an error and never wrong code. **Rejected: each struct that can change goes to C.** Stock Julia refuses it, so a program would run only in Giulia.
- **C can keep the address, and it can write.** So the value gets the bit of [decision 96](#96-a-value-whose-address-c-saw-does-not-move), and the call changes the object, as for an array. The step of the change
  names the field, as an assignment does. So `declares(writes(Ref{Int32}.x))` covers it. A traced run notes this field, and `explain` shows what C wrote.
- **Shown by:** "a `Ref` gives what that of Julia gives, also in a call of C" in [LibraryFunctionTest.jl](../../test/LibraryFunctionTest.jl), "a value that C wrote into a `Ref`" in
  [ExplanationTest.jl](../../test/ExplanationTest.jl), the messages in [CheckerTest.gl](../../test/CheckerTest.gl), and the program of [WindowTest.jl](../../test/WindowTest.jl).

## 180. A test has a clock of its own

> **Status:** built; the owner approved the design on 2026-12-23 · **Read more:** [language.md](../package/compiler/language.md#the-clock), [tasks.md](../package/runtime/tasks.md#the-line)

```julia
function test_retry()
    start = time()                   # 1.7672256e9, which is 2026-01-01 00:00:00 UTC
    sleep(3600)                      # takes no time
    return time() - start >= 3600    # true, in each run and on each machine
end
```

- **The clock jumps.** It starts at a fixed time, each read moves it by 1 µs, and it jumps to the time of the next task that sleeps when no task can run. So the result of a test with a `sleep` holds as each other one, and
  1,000 tests with a `sleep(10)` need less than 1 s in all.
- **Why each read moves it:** a loop that waits with `while time() < limit` must end. **Rejected: a clock that stands still between two sleeps.** Such a loop then ends only at the time limit of the test.
- **One clock for `time`, `time_ns`, `sleep` and `Timer`.** On a machine, two clocks show these times, and one of them can go back. A test does not see this.
- **`time`, `time_ns` and `sleep` are no effect outside of the program,** also in a program that has the clock of the machine. They have the facts of `objectid` of a value that can change: a method with one of them
  can keep neither `!writes` nor `same_result`. **Rejected: a word of its own for an input.** Each rule about facts then needs a case for it.
- **A test that declares `outside_effect` has the clocks of the system. Its result stays until a name of its record changes, and it can be old when the run touched the outside.** The run notes each use of a clock, the random
  numbers, a file or another program of the system. The answer has the number of these kept results in `can_be_old_count`, and `giulia test <branch> --again-outside` runs exactly these tests again. **The owner** approved this on
  2026-12-28 ([the plan](../../plan/done/a-set-runs-only-the-tests-that-a-change-reaches.md)). **Rejected: a test that touched the outside runs each time.** Of the 1,395 tests of the platform of the editor, 621
  touch it, and an edit that no test reaches then waits 46 s for them. **The price:** a test that stopped because the machine was busy keeps this result until its code changes or somebody runs it again. The machine code of a test can be equal with and without the declaration, so its text has a line that says it: a kept result of the test without the
  declaration then does not hold. This line is a proposal of the assistant.
- **`giulia run`, an instance and an executable** have the clocks of the system. The report and the profile of a test have the clock of the test.
- **The random numbers follow the same rule.** A test starts as after `Random.seed!(0)`, and each task gets its numbers from its maker, as in Julia. So the numbers do not depend on the order of the tasks. They are those of Julia
  for the same seed, because [Random.c](../../runtime/Random.c) follows its code. **Rejected: numbers of our own.** Then no test can compare a program with stock Julia, and a seed in a ported test gives other values.
- **Shown by:** "a test has a clock of its own, which jumps when no task can run" in [TestRunTest.jl](../../test/TestRunTest.jl), and "a test has a clock of its own and keeps its result, and one that declares the
  effect has the clocks of the system and a result that can be old" in [NewServerTest.jl](../../test/NewServerTest.jl), for both servers.
  For the numbers: [RandomTest.jl](../../test/RandomTest.jl), and the random programs of the comparison `tasks`.

## 181. One function writes the bytes, and its methods are code of the language

**Built** in step 1 of [the design of part 4.4](../../plan/pending/the-language-gets-the-values-of-julia.md#the-design-of-part-44) ([LanguageText.gl](../../compiler/LanguageText.gl), [Checker.gl](../../compiler/Checker.gl),
[Selection.gl](../../compiler/Selection.gl)). **The owner** approved the design on 2026-12-23, with the rule that the print belongs to the language and not to the library. The other points are proposals of the assistant.
[language.md](../package/compiler/language.md#an-output) has the forms.

- **`write(io, text)` is the one function that writes the bytes of a print.** `print(io, a, b)` and `println(io, a, b)` are one call of it, with the text of all their values. So an own type of `IO` needs a method of `write` and nothing more.
- **The methods of the language for `write` stand beside those of the program.** A call selects one of all, by the rule of each other call, and an own method wins when it takes fewer types. The slot of a method of the language is
  `language write(IOBuffer, String)`, so the record of a test names it. A program can write methods with a type of its own, as for [an operation](#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs).
- **Their code is a text in Giulia,** which the compiler carries as a constant. The compiler reads and checks a method when a program reaches it, as each other method. So a new method of the language needs no rule in the checker, in the facts and
  in the machine code.
- **A type with a method for a byte takes each text,** because the method of the language for an `IO` goes byte for byte, as in Julia.
- **An `IOBuffer` is a struct with an array of bytes.** Only the code of the language reads its field. A program gets the bytes with `Base.take!`. The name has the `Base.`, so a library can have a function `take!` for its own types.
- **`return print(…)` is a print and then the end of the function.** The editor has this form in many methods of `show`. A print still gives no value, so `x = print(…)` is an error.
- **Rejected:** a call of `write` for each value of a print, as in Julia. It costs a call and a copy for each value, and only an own method of `write` sees the difference.
- **Rejected:** an address and a count as the values of the one function, as `unsafe_write` in Julia. An address comes only from C ([decision 128](#128-an-address-comes-only-from-c-and-ptrt-is-a-type-as-vectort-is)).
- **Cost:** `IO`, `IOBuffer` and `write` are names of the language, so a program can not have a struct or a function with such a name. The checker does not assume that the first value of `write` is an `IO`, because a path can stand there later.
- **Shown by:** [WriteTest.jl](../../test/WriteTest.jl), which compares each form with stock Julia, and has the errors, the facts, the tests that an edit repeats and the answer of `explain`.

**The print of each value,** in step 2 of the same design ([LanguagePrint.gl](../../compiler/LanguagePrint.gl), [ShownValue.h](../../runtime/ShownValue.h)). **The owner** approved it with the design: the print is code of the language, and a new name repeats the
tests that wrote it. The other points are proposals of the assistant. [language.md](../package/compiler/language.md#the-print-of-a-value) has the rules, and [machine-code.md](../package/compiler/machine-code.md#the-print-of-a-value) the parts.

- **An own `show` or `print` is one more method of a call.** So the facts of a method, an exception, a task and the search for free memory need no rule for it. **Rejected:** a print in C that calls own methods in the middle of its work.
- **An own method takes two arguments, and only types of the program at the second place.** So no program changes the print of a number or of an array. `Function` is no such type here, in contrast to the methods of an operation: the print of a function is its name.
- **An own `show`, `print` or `showerror` without a written result type gives no value,** and each value that it returns goes away (`drops_results` of [BlockValue.gl](../../compiler/BlockValue.gl)). So a call has its result before the check of the method, as for
  [`hash` and `isequal`](#190-hash-and-isequal-are-functions-of-the-language-and-a-struct-with-its-own-equality-has-no-hash), and the methods for a tree of objects make no circle of result types. In the editor, about 60 methods need it. **Rejected:** an error for a returned value, as for `hash`,
  because `return write(io, text)` is right in Julia. **Rejected:** the type of the text without the check of the body, such as `Nothing` for `(print(io, "<"); show(io, part))`: a `show` that ends with a call of another function then still waits for itself.
- **An error in a method of the language stands at each call that reaches it** ([LanguageError.gl](../../compiler/LanguageError.gl)). No agent can edit this method, and its written result type hides its error from the callers. An example is a print of an `Any` that
  reaches a call whose method the run can not select. `ASK_FUNCTION` finds the error, and a request finds it the same way. **Rejected:** the error in `ASK_BODY`. An own `show` that prints an `Any` would wait for itself.
- **The answer of `evaluate` and of `explain` keeps the print in C** ([decision 114](#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)). It shows each field, and no code of the program runs for it.
- **A run process gets the names of now,** and not the long numbers of the store, because a program can compare and cut a text with a name in it. An `update` gives an instance each name of a type that changed.
- **The record of a test names each thing whose name is in a text,** as `name Box`, and its key is the name of now. So a new name repeats exactly these tests. The row is in the record of the selections, one time for each type.
  **Rejected:** a second bit in the mark of the slot. The answer of a run lists the marked slots, and it has no place for this bit.
- **An own type of `IO` gets a text of the language as one `String`,** and in an `IOContext` byte for byte, as in Julia.
- **A struct below `Integer`, `AbstractString` or `AbstractChar` has the print of a struct.** The print of stock Julia stops there. **Rejected:** an error of the checker, because only the run knows the type of a value in an `Any`.
- **Cost:** `show` and `repr` are names of the language. The compiler has about 1,000 lines more, and a program that prints a value of an open type has the code of the whole print.
- **Shown by:** [ShowTest.jl](../../test/ShowTest.jl) with each kind of value and with the names in both servers, and the comparison `prints` with random structs, own methods and values against stock Julia. [OwnPrintTest.jl](../../test/OwnPrintTest.jl) adds, changes and
  deletes own methods beside 18 forms of a print, and compares each kept outcome with a new run. The comparison `again` does this with random edits.

**The texts of the exceptions,** in step 3 of the same design ([LanguagePrint.gl](../../compiler/LanguagePrint.gl), [output.gl](../../library/library/output.gl)). **The owner** approved with the design that `showerror` writes the text of Julia, and that `sprint`
and `take!` belong to the library. The other points are proposals of the assistant. [language.md](../package/compiler/language.md#the-text-of-an-exception) has the rules.

- **`showerror` is a function with a list of methods, as `show` is.** Its texts for the exceptions of the language are code of the language. Only two of them need the run process: the types of a `MethodError` and the two numbers of an `InexactError` are known there
  at the throw, and the exception keeps them in a field that no program can read.
- **The text of a `MethodError` keeps marks and no names.** `showerror` puts the names of now in when it writes the text. **Rejected:** the names at the throw. Then each run needs the names of all methods, and the record of a test depended on the
  other tests of the same run, because the run process makes the text of a call one time.
- **A list of calls in a text has only the names of the methods.** A method has no file and no line. **Rejected:** the expression of each call, as in the answer to an agent. The run process does not have the text of the program, and a test would depend on this text.
- **Only a run whose code can write the name of a call gets these names.** The code marks this with a slot in its record. **Rejected:** the names with each run, because most tests write no such text and the count of the names is that of all methods.
- **A list has at most 20 calls,** the first 15 and the last 5, as [the answer to an agent](../package/runtime/runtime.md#the-calls-that-waited). Julia joins calls that repeat. This would need the whole list, and the run process keeps only these 20.
- **`Base.get` and `Base.take!` are the names of the language,** so the library has `get` and `take!` with methods for dictionaries and channels too.
- **`:key => value` stands only in the brackets of an `IOContext`,** until the language has pairs as values.
- **What is shorter than in Julia:** the list of the fields in a `FieldError`, and the methods that Julia proposes behind a `MethodError`. An agent gets both from the compiler, with the names of now.
- **Cost:** `showerror`, `IOContext`, `Base.get` and three names with a `%` are names of the language. An exception of a call that finds no method has one text more in memory.
- **Shown by:** [ShowErrorTest.jl](../../test/ShowErrorTest.jl), with 151 exceptions, 62 uses of an output and its keys and 9 lists of calls against stock Julia or against their exact texts, and with the names in both servers.

**The end of an executable,** in step 4 of the same design ([Build.gl](../../server/Build.gl), [Executable.c](../../runtime/Executable.c)). **The owner** approved with the design that an executable shows the text of its own `showerror`, and that the print in C stays in
`giulia` for now. The other points are proposals of the assistant. [executable.md](../package/runtime/executable.md#the-text-of-a-value-that-ends-the-run) has the parts.

- **An executable has no print of a value in C.** Its small run process has 37,584 bytes less, and each file has only the print that its values need.
- **The code that can end a run with a value names the type of this value,** and the build adds the function for its text. **Rejected:** a `try` around the start function. It takes each fault too, and then each file has the print of every value.
- **A test compiles nothing more for it,** because the slot has no code of its own, and `giulia` prints the value in C. So a new `showerror` repeats no test that only throws the exception.
- **The run process calls the function where the value was thrown,** and not after the end of the run, because the value is still in memory there. So a search for free memory in the `showerror` works as in each other call.
- **When `showerror` throws, the reason has the name of the type,** and the name of the type of the second exception. No second text is tried.
- **When the text can reach an own `show` that can not run, the file has no function for it,** and the reason has the name of the type. **Rejected:** a build that stops, because the program does not call this `show`.
- **Cost:** a file that throws a value whose type only the run knows has the texts of all exceptions: 254,808 bytes, against 226,913 for a file that only prints such a value.
- **Shown by:** [BuildTest.jl](../../test/BuildTest.jl), with ten ends of a run and the sizes of the files, and the comparison `prints`, which holds the print in C and the print in the language equal.

## 182. An executable keeps its output in the buffer of the C library

**Built in [Executable.c](../../runtime/Executable.c)** for [section 23.1](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#231-a-buffer-for-the-output-of-an-executable)
of the plan of the measures. **The owner** approved the buffer on 2026-12-23. **The rules are proposals.** A `print` puts its text into the buffer of `stdout`, and the C library writes it in blocks of 64 kB.
A terminal gets each text at once. [executable.md](../package/runtime/executable.md#the-output) has the table of the moments when the buffer goes out.

- **Why:** a call of the system for each line needs more time than the program. The towers of Hanoi with 20 disks print 1,048,575 lines. A program in C needs 48 ms with a buffer, and 238 ms with a call of the
  system for each line.
- **The buffer of the C library, and not one of our own:** the lines of the program and of a C function such as `puts` then keep the order of their calls.
- **The text goes out before each wait** of the program: for a time, and for its tasks. A reader then sees all that the program printed before it waits.
- **The text also goes out at a signal** that ends the process, such as `SIGTERM` or a crash. A program in C loses it there. An error is the time when a person needs the last lines most. The writer
  takes no lock and no memory there, and it does not wait for a reader.
- **A test, `evaluate` and `explain` have no such buffer.** Their text lies in shared memory and needs no call of the system.
- **Rejected:** a call of the system for each print, because of its time. **Rejected:** a buffer also at a terminal, because a person then sees the lines late.
- **Cost:** `SIGKILL` loses the text in the buffer. A C function that calls `write` for the standard output itself can write before an older text of the program.
- **Shown by:** "an executable keeps its output in a buffer when no terminal reads it" in [PrintTest.jl](../../test/PrintTest.jl), with a case for each moment of the table.

## 183. A build makes code for the processor of the machine

**Built in [Build.gl](../../server/Build.gl) and [Processor.c](../../runtime/Processor.c)** for
[section 23.2](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#232-code-for-the-processor-of-this-machine) of the plan of the measures. **The owner, 2026-12-23:** "we should
compile for the native CPU by default unless a different is asked for". **The option and the check are proposals.** `giulia build` makes the code for this processor, and `--processor x86-64` makes it for each
x86-64 processor.

- **The tests run this code too.** So the tests check the code that people run, and a build takes the blocks of the tests from the store.
- **The file names the instruction sets that its code can use,** and the run process compares them with those of its processor. Without the check, a run on an older processor ends at some later time with
  `SIGILL`, and nobody knows the reason. The check names the missing sets and the option.
- **A table of our own, and not the list of LLVM:** an executable has no LLVM, so the run process must ask the processor itself. The build asks with the same function, so both use one table. A test compares it
  with the list of LLVM on each machine that runs the tests, and it fails for a set that is in neither the table nor the list of the test.
- **The check asks for all sets of the processor of the build,** also when the program does not use them. LLVM does not say which ones it used.
- **Rejected:** a comparison of the names of the processors, because a newer processor has another name and runs the code. **Rejected:** both codes in one file, because each file gets larger.
- **Cost:** the bytes of a file depend on the machine of the build, and a person who gives a file to others must know the option.
- **Shown by:** "a build makes code for the processor of this machine, and with --processor x86-64 for each one" in [BuildTest.jl](../../test/BuildTest.jl).

## 184. A check says which open uses can mean a field

**Built** in parts 1 to 4 of step 5 of [a field is found by its name](../../plan/pending/a-field-is-found-by-its-name.md#17-the-design-of-step-5) ([Query.gl](../../compiler/Query.gl), [Thing.gl](../../compiler/Thing.gl),
[LostField.gl](../../server/LostField.gl)). **The owner** decided on 2026-12-24 that `uses main Label.size` gives only the [open uses](#53-an-open-use-of-a-field-keeps-its-name) that can mean `Label`, without an option for all of them,
and that a `rename` runs the tests when the program finds fields by their names. The other points are proposals of the assistant in the work on the step.

- **The binder keeps the names,** and not the types: for each name of a field, the things whose content uses it without a number. The name is in the content, so the table `field_users` needs no answer of the compiler.
- **A query checks these things again.** The check gives the type of the object of each use. The use is in the list when a value of this type can be a `Label`.
- **A method with type parameters** has a check for each exact code that a call reaches, and these types count. Without such a code, the limit of the type parameter counts.
- **The general code of such a method counts too when the program needs it.** Its object has an open type, so each use in it can mean `Label`. A call can reach the method only as a value, as in `call_with(get_size, item)`.
  No kept question then leads from the general code back to a definition, so the search goes forward from each definition ([NeededSlots.gl](../../compiler/NeededSlots.gl)), and only when the way back finds nothing.
  The rule is that of the errors of such a code ([decision 174](#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)). So the list can have a use that no run comes to: the compiler does not know which call gets a value from an open place.
  The facts of a method and the uses that an edit loses follow the same rule.
- **An object without a type** has an error, or its code never runs. Such a use is under `unbound`, because the agent must look at it and the compiler can say nothing about it.
- **`rename`, `set` and `merge` list the open uses** of each name that a struct loses. A use that the check reports is in `errors` or `warnings` already, so the list does not have it.
  When a function has an error, or calls one with an error, the check knows no type from there on, and the answer names no other use in it. So the list has each use there without a type.
- **The names that a struct lost come from its text before and now,** and not from the changes of the fields. A field that its struct does not have any more keeps its name while a use has its number, so nothing of the field itself
  changed then.
- **A merge looks at two programs from before:** that of the branch, and that from which the merge takes its parts. When only the second one had the name, the list has only the definitions whose content the merge changed.
  An edit in an older program follows the same rule.
- **The texts and the symbols that are equal to the old name** are in a list of their own, but only when the program has code that gets a field by a name that is a value. **The owner** decided this on
  2026-12-24. Such code has a mark in `field_users`: a row with the name `getfield`. One query of the store finds the definitions whose text has `"size"` or `:size`, and their trees decide.
- **A `rename` runs tests only when an open use has the old or the new name, or when the program has this mark.** No run looks for any other name of a field. But a new name can also change a text that a test compares, such as
  `string(Label(1))`. The answer then runs no test, and the next `giulia test` does. The changes of a `rename` have half of the room in each case, because only the stored program says whether the tests run.
- **An entry has the number of its tests,** from the record of each test, also of one with a kept result: the definitions that it used, and the names that it looked for in a struct. The
  process of the tests counts them, because it has the records in memory. For a text, a test that read all names of the struct counts too, because its code can compare the text with each name that
  `fieldnames` gives.
  In an exact code of a method with type parameters, the compiler answers `hasfield(T, :size)` itself, so the record of the test has no name. A test that used such a code counts too.
  The small code that computes a default value belongs to its method, and the value of a constant is in the code of each definition that uses it.
- **Rejected:** the readers of the questions `size(Item)` that the checks ask. An exact code whose type has the field asks no such question, `hasfield` with a type that only the run knows does not ask one, and code that
  never runs asks nothing. The check must then ask more, and each edit pays for it.
- **Rejected:** the names in the table `users`. Each edit of a function with `.size` then reads all other definitions with `.size`.
- **Cost:** one check for each definition with the name, only in the request that asks. An edit writes one row for each new name in a definition.
- **Shown by:** "the uses of a field that only the run finds" in [FieldNameServerTest.jl](../../test/FieldNameServerTest.jl), "a method that a call reaches only as a value" in
  [GeneralAnswerServerTest.jl](../../test/GeneralAnswerServerTest.jl), the comparison `queries`, which finds the types a second time in the questions of the compiler, and the comparison `field-renames`, where each test that a new name
  breaks used a definition of the lists.

## 185. The signs of `div` and `rem` are other names of these functions

**Built** in step 1 of [the language gets four more signs](../../plan/done/the-language-gets-four-more-signs.md) ([FixedNames.gl](../../compiler/FixedNames.gl), [Reader.gl](../../compiler/Reader.gl),
[Printer.gl](../../compiler/Printer.gl)). **The owner** approved the design on 2026-12-23: the store shows `a ÷ b` for `div(a, b)` and `a % b` for `rem(a, b)`, and `x % UInt8` stays out of the plan. It came with [decision 358](#358-the-low-bits-of-a-number-the-members-of-a-union-and-map-with-names-that-only-the-run-knows). The other points are
proposals of the assistant in the work on the step. [language.md](../package/compiler/language.md#the-signs-of-div-and-rem) has the forms.

- **The tree has only the function,** because `(÷) === div` and `(%) === rem` in Julia. So the checker, the code, the summaries and the own methods of a program need no rule for the signs, and one meaning has one text.
- **The reader gives a sign its function where the name of a C type gets its meaning:** at a value and at a call, and not in the parser. So each place that wants a new name refuses `÷` as it refuses `+`. A probe with the change in the
  parser took `÷(a, b) = a` for a local function `div`, and Julia refuses this text.
- **A variable with the name `div` or `rem` hides only the name,** and not the sign. The printer has no text for the function as a value beside such a variable, so there `÷` as a value is an error. Julia takes it.
- **The printer writes the sign only for a call with two values and no keyword.** A sign counts as one letter in the width of a line, though `÷` has two bytes.
- **Rejected:** functions of their own in the library for the two signs. A method `Base.div(a::Money, b::Int)` would then not hold for `a ÷ b`. Also rejected: a tree that keeps the form of the agent, because each part that asks for
  `div` must then know both.
- **Cost:** a definition that an older version stored has the old text in the store. `show` and `save` write the new one, but `load` refuses files that an older version saved with `div(a, b)`
  ([git.md](../package/server/git.md#limits-of-today)). The names behind `%=` in the table of the fixed names have new numbers.
- **Shown by:** [SignTest.jl](../../test/SignTest.jl) with both readers, the printer and runs against stock Julia, and the comparisons `reader`, `printer`, `language`, `operations` and `numbers`, which write both forms.

## 186. A condition and a test keep a set of the language

**Built in [Restriction.gl](../../compiler/Restriction.gl) and [Cause.gl](../../compiler/Cause.gl)** by step 4 of
[a function keeps a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md). **The owner** approved the step with the plan on 2026-12-22. The points below are decisions
of the assistant in the work on the step. A condition and a test had a rule of their own, with messages of their own. Each of the two is a set of restrictions now, and one rule checks it:

| Set | Its restrictions | Who keeps it without a word in the text |
| --- | --- | --- |
| `condition` | `!writes`, `!outside_effect`, `ends` | a `requires`, a `provides`, each measure, and a `maintains`, which keeps `same_result` too |
| `test` | `!outside_effect` | a test without `declares(outside_effect)` |

```julia
keeps(area, condition)                          # each method of `area` can stand in a condition
const Checked = restrictions(condition, exact_types)
```

- **Both are words of the language,** as `ends` is one. So `keeps(condition)` says that a method can stand in each condition, and no set of a program can have one of the two names.
- **The rule for an expression is the rule for a method.** An expression has no slot, so no question has its facts. The rule solves its local facts in memory, with the variables that it reads as
  arguments, and the solution and the summary are those of a method.
- **An error names the word, the set and the way to the cause:** "a `requires` keeps `!writes` of `condition`, and this call can change values: in add_zero!(Vector{Int}), `push!` changes a value".
  The old message named only the called method, and `explain --facts` had the rest.
- **Who keeps a set without a word in the text accepts a promise.** A method that declares `!writes` can stand in a condition, as before. A `keeps` in the text accepts no promise, also in a test.
- **The message names what helps.** When the compiler can not say, it names the word that the called method can declare. When the call selects its method, it names the word that the function can keep.
- **Only a sure effect breaks the set of a test.** The run of level 2 stops at an effect that the compiler can not see, as before. A condition has no such check of its own, so it needs a yes or a promise.
- **A test can print, and `keeps(test)` can not.** The run process takes the text of a test ([decision 173](#173-a-print-is-an-effect-of-a-method-and-not-of-a-test)). But a set stands for its words,
  and a method that prints does not have `!outside_effect`. **Rejected: a tenth fact, "no effect but a print".** Each summary would hold it for this one word.
- **One error for each step, and one error for each word in an expression.** A step that breaks a word for sure comes before a step about which the compiler can not say. So the second of two such calls
  in one `requires` gets its error after the first one is right.
- **Two rules stay apart.** A `maintains` reads only what its struct holds, which is no fact of a method. And the rule of a `declares` compares a promise with what the compiler finds.
- **Shown by:** the tests under "A condition keeps the set `condition`" and "`condition` and `test` are sets of the language" in [CheckerTest.gl](../../test/CheckerTest.gl).

## 187. A request of the server searches for free memory late

**Built in [Machine.c](../../runtime/Machine.c), [Server.gl](../../server/Server.gl) and [Holder.gl](../../server/Holder.gl)** by step 1 of
[the plan of the check on all processors](../../plan/pending/the-check-of-a-program-uses-all-processors.md). **The owner** approved the late search and the limit of 8 GB with the plan on 2026-12-23. The way to
build it is a choice of the assistant. In the process of a request, a search that is due waits until the run took 1 GB, and since [decision 294](#294-a-block-can-have-a-memory-of-its-own) 512 MB. The limits of
[decision 162](#162-the-next-search-starts-after-32-times-the-bytes-that-live-from-64-mb-to-256-mb) hold for each other process, and for a request when less than 8 GB of memory are free.

- **Why:** each search goes through all values that live, and they grow with the program: up to 429 MB for 9,200 functions. The check takes 17.7 GB for them, so with the usual limits it searches 58 times, which takes
  8.5 s. With 1 GB between two searches, it searches 17 times, which takes 3.0 s. The memory of a request goes back to the system at its end in each case.
- **What it gives:** the `set` of a whole program with 9,200 functions needs 12.4 s in place of 17.2 s, and with 18,400 functions 31.0 s in place of 39.3 s
  ([large-check-times.jl](../../probe/large-check-times.jl)).
- **Cost:** the largest memory of the server and its processes during the `set` of 9,200 functions is 1.5 GB in place of 0.9 GB.
- **Cost for the edits after it:** the values that live lie among more freed ones, so the next holder keeps 147 MB in place of 129 MB for a program of 2,300 functions. An edit of one function then took about
  2 ms more, of 50 ms. For 9,200 and 18,400 functions the measure shows no difference.
- **When the free memory is read:** at the moment when a search is due, and not at the start of the request. So a small request pays nothing, and the number is that of the moment that matters.
- **Many requests at the same moment:** a search waits for 256 MB more, and then the process reads the free memory again. So ten requests that all see 8 GB take at most 2.5 GB before they look again, and then
  they search at the usual limits. **Rejected:** one look and then 1 GB. Ten requests could then take 10 GB when 8 GB are free.
- **The limit of a control group counts,** such as that of a container or of a job. In a group of 4 GB, the `set` of 9,200 functions had the usual limits, with 0.95 GB. With a reserve of 1.5 GB, four requests with 4,600 functions
  each took 3.2 GB of these 4 GB at the same time. With a reserve of 0, the system ended one of them. The memory of files that the system can take back counts as free there, as it does for the machine ([decision 267](#267-a-process-of-the-server-has-8-gb-of-memory)).
- **The freed pages stay for the run.** Without this, each search gave up to 750 MB back, and the run took the same pages again. The kernel then needed 21 % of the time, and the gain was 17 % in place of 28 %.
- **Which requests keep the usual limits:** the request of `giulia run`, because it stays as long as the program runs. And the process of an edit that becomes the next holder goes back to the usual limits.
- **Rejected:** the late search for each run. A program of a person would then need 1 GB in place of 67 MB.
- **Rejected:** large pages of the system (`MADV_HUGEPAGE`) for a request. In one run, the `set` of 9,200 functions was slower with them than without.
- **The read of the free memory keeps the error number of the last call of C,** because a search can come between this call and the read of its error number.
- **An executable does not carry the code that reads the free memory,** because only `delay_searches` and `watch_free_memory` name it. So the small run process has the same size as before.
- **The measures** ([run-measures.jl](../../test/run-measures.jl)) keep the usual limits, so their numbers do not depend on the free memory.
- **Shown by:** "a request searches late when the machine has the free memory, and its answer stays the same" and "a search that asks the system for the free memory keeps the error number of the last call of C" in
  [HolderTest.jl](../../test/HolderTest.jl).

## 188. A method with type parameters has one general code for the types that only the run knows

**Built** by part 3 of step 4 of [a call selects its method](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) ([SelectionCode.gl](../../compiler/SelectionCode.gl),
[MadeType.gl](../../compiler/MadeType.gl), [TypeMatch.h](../../runtime/TypeMatch.h), [MadeType.h](../../runtime/MadeType.h)). **The owner** approved the design of step 4 on 2026-12-22. **The owner** decided on 2026-12-24
that a general code runs a condition without the check of the compiler: "Run a condition without the check when only the run knows the type." The other points are decisions of the assistant.

- **The rule:** a call whose values have types that the compiler knows runs an exact code, one for each list of types. A call that selects its method in the run reaches the general code of the method, which is one for all
  types. [machine-code.md](../package/compiler/machine-code.md#the-exact-codes-and-the-general-code-of-a-method) has both codes.
- **Why no exact code for the types of the run:** an executable has no compiler, so it can not make a code for a type that it meets first in the run. Julia compiles such a code while the program runs.
- **The run finds the types of the type parameters** when it selects the method, with the rules of the compiler, and gives the general code a list of them. So `Vector{T}`, `Box{T}` and `value isa T` mean the types of
  this call.
- **The run makes a type that none of its code names,** such as `Box{Box{Int}}` in a function that puts a value into one box more at each call. The type has a number, a description and a name as each other type.
  A run has the code that its calls reach. So a type that only a function without a call names, or only a field of a struct, is also one that the run makes.
- **Only a run whose program never changes makes a type:** a test, a call, a profile and an executable. An instance and `giulia run` stop there, because the number of such a type means nothing after an update.
- **A stop is no wrong result.** A form that the general code does not have ends the run with "not in the language yet", at the place of the form and not before it.
- **Cost for a call:** a selection in the run needs 216 instructions, also without type parameters. `Box{T}(value)` needs 596 and `value isa Box{T}` 416, measured on 2026-12-24.
- **Cost for an executable:** the code that matches and makes types is a part of the small run process, so each executable has it, also when its program has no general code: 273,608 bytes in place of 241,200.
- **Rejected:** the match of the types in the general code itself. Each caller would then write a match for each method that can fit.
- **Rejected:** the forms of the fields and of the limits in the description of each struct. Each program with a `Box{Int}` would have them, and only a general code reads them.
- **Shown by:** [GeneralCodeTest.jl](../../test/GeneralCodeTest.jl), [MadeTypeTest.jl](../../test/MadeTypeTest.jl), [MadeTypeDescriptionTest.jl](../../test/MadeTypeDescriptionTest.jl), [GeneralConditionTest.jl](../../test/GeneralConditionTest.jl), [HiddenComparisonTest.jl](../../test/HiddenComparisonTest.jl) and the random comparison
  `type-parameters` of [run-comparisons.jl](../../test/run-comparisons.jl), beside stock Julia. A run process with `-DCHECK_MADE_TYPES` makes each type of the program again and compares its description with that of the compiler.

## 189. Two signs are operators without a meaning in the language

**Built** in step 2 of [the language gets four more signs](../../plan/done/the-language-gets-four-more-signs.md) ([Reader.gl](../../compiler/Reader.gl), [Checker.gl](../../compiler/Checker.gl),
[OpenOperation.gl](../../compiler/OpenOperation.gl)). **The owner** approved the design on 2026-12-23, also that the language takes `|>`, and ordered the step on 2026-12-24. The other points are proposals of the assistant in the
work on the step. [language.md](../package/compiler/language.md#the-signs-without-a-meaning) has the forms.

- **`f ∘ g` and `x |> f` are calls of methods of the program,** with the rule of `==(x)` in [decision 177](#177-a-comparison-with-one-value-and-the-opposite-of-a-function-are-calls-of-methods-of-the-program): a method can take
  each type, and no edit changes what the language means. One function, `needs_program_method`, has the rule for the three forms.
- **The library has the methods of both signs** in the group `library/function.gl`. `f ∘ g` gives a `ComposedFunction` with the types of its two functions, as in Julia.
- **`x |> f` can be a statement,** because it is a call of `f`, as `f(x)` is. `f ∘ g` as a statement makes a function that nothing uses, so it is an error.
- **At run time, a call without a method ends the run** as each operation that only Julia has, and no `catch` takes it. Julia has a method for all values, so a `MethodError` would send the program another way.
- **Rejected:** the reader makes `f(x)` of `x |> f`. Julia computes `x` first and then `f`, and the call `f(x)` computes `f` first. Also rejected: a thing of the program with the name `∘`, because a sign is no name, and a
  program with `Base.:∘` from Julia then needs one more rule.
- **Cost:** `x |> f` has a result of the type `Any`, also when `f` has one type of a result. The numbers of the comparisons of open values and of the names behind `÷` moved, so the code of such comparisons has other bytes.
- **Shown by:** [SignTest.jl](../../test/SignTest.jl) with both readers, the printer, the messages, and runs in which stock Julia uses its own `∘` and `|>`; [OperationServerTest.jl](../../test/OperationServerTest.jl) for the edit
  of a method; and the comparisons `reader`, `printer`, `language` and `operations`, whose programs have own methods of both signs.

## 190. `hash` and `isequal` are functions of the language, and a struct with its own equality has no `hash`

**Built in [LanguageMethod.gl](../../compiler/LanguageMethod.gl), [OpenOperation.gl](../../compiler/OpenOperation.gl) and [OpenOperation.h](../../runtime/OpenOperation.h)** by part 3 of step 4 of the
[plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#loops-pairs-and-hash). **That a struct with its own `==` and without its own `hash` has no hash: the owner, decision 2 of section 18 of this plan. That the two are functions of the
language and no code of the library: the owner, 2026-12-24. The other points: proposals of the assistant.** [language.md](../package/compiler/language.md#a-key-isequal-and-hash) has the rules for a program.

- **Why the language has them:** a function of the library can not know whether the struct in an array or behind a value of an open type has its own `==`. A probe with library code agreed with Julia for 2,401 pairs of values, and was wrong for two cases: a struct with an own
  `==`, and `[NaN]`. The functions have the mechanism of `==`: a method of the program wins, and else the language has a tree for the exact types.
- **How the answer "this struct has its own equality" is found:** at the edit, the compiler asks which method `==(T, T)` and `isequal(T, T)` select. In the run, the code of `select hash(Any, UInt64)` asks the blocks `has ==(Any, Any)` and `has isequal(Any, Any)`,
  as `hasmethod` does, and only for a struct without its own `hash`. It asks also when the program has no own equality. So the first own `==` changes no code, and an edit runs only the tests that hashed a value of this struct.
- **A call that the run can not select is an error of the callers too.** `isequal(a, b)` calls `a == b` with the same types, and `hash(a)` asks for the methods of `==(a, a)` and `isequal(a, a)`. When `a == b` has an error at a place, such as for an
  own `==` with a type parameter and a value of an open type, `isequal` and `hash` have this error there. The three functions share the list of these calls, so no edit gets to the machine code without it. The caller gets the error with the result type of the call, as for each other
  function that a run selects. So these functions need no walk behind each call, as a print does ([LanguageError.gl](../../compiler/LanguageError.gl)).
  An own `==` with `::Bool` and an error in its body does not hide the type of the call. The method has the error, and the search for the functions that can not run ([ShowAnswer.gl](../../server/ShowAnswer.gl)) goes from it to the callers. This search has the
  call of `==` in `isequal`, so only the tests that can reach the method are blocked.
  An own method of them does not wait for itself on this way: the type of `isequal` and of `hash` is known before the body, and an own `==` that can reach itself needs a written result type.
- **An own `hash` has two arguments,** and the seed has the type `UInt64`. In Julia, `hash(x)` calls `hash(x, seed)`. An own `hash(name::Name)` gives a value two hashes there, one alone and one in an array, and `hash(name::Name, seed)` is ambiguous with the method of Julia for each value.
- **The type of the result is a part of the function:** `UInt64` for `hash`, and `Bool` for `isequal` with two values. So a call has its type before the check of the method, and methods for a tree of objects make no circle. A result of another type is an error at the method.
- **The numbers:** a whole number is mixed with the seed by the last step of SplitMix64, as in `objectid`. A float with a whole value has the hash of this whole number. As in Julia, `-1` and the `UInt64` with the same bits share a hash. An array and a tuple start with their length, and
  add the hash of each element. Each other value is `hash(objectid(x), seed)`.
- **A type has the number of its slot for `objectid`** ([decision 98](#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)), and not the address of its description. So a hash of a type is the same in each process of a store.
- **`==` of two `WeakRef`** is `isequal` of their values, as in Julia, now that the language has `isequal`.
- **Rejected: the hash of `objectid` for a struct with its own `==`,** as in Julia. Two equal keys then have two hashes, and a dictionary loses an entry without a message. **Rejected: the numbers of Julia.** They need its code for the bytes of a text, and no program can use them.
- **Limit:** only an equality of two values of one struct counts. A struct with an own `==(a::Name, b::String)` keeps the hash of `objectid`, so `Name("a")` and `"a"` are equal and have two hashes, as in Julia.
- **Shown by:** [HashTest.jl](../../test/HashTest.jl). Each pair of 93 values agrees with stock Julia, with exact and with open types, and 10,000 random pairs of nested values keep the rule. "a new equality of a struct runs the tests that hash its values" in
  [OperationServerTest.jl](../../test/OperationServerTest.jl) has the edits, for both servers. [OwnComparisonTest.jl](../../test/OwnComparisonTest.jl) has 56 forms that reach an own `==`, `isequal` or `hash`, each with an added, a changed, a broken and
  a deleted own method, with and without a written result type, against stock Julia and against `test --again`. The random comparisons `language`, `operations`, `questions` and `binder` have `isequal` too.

## 191. A method declares how deep its calls go, and how many bytes a call makes

**Built in [Bound.gl](../../compiler/Bound.gl), [Summary.gl](../../compiler/Summary.gl), [LlvmText.gl](../../compiler/LlvmText.gl) and [Machine.c](../../runtime/Machine.c)** by step 10 of
[the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). **The owner, 2026-12-23 and 2026-12-24:** a bound for the depth of the calls and for the memory, no bound
of time, and the two main choices: the declared depth says how deep a method runs inside itself, and the bytes are those that a call makes. **The rest: a proposal.**

```julia
function get_sum(node::Node)::Int
    declares(ends(depth = 50))                       # at most 50 calls of `get_sum` wait inside each other
    ...
end

function copy_items(items::Vector{Int})::Vector{Int}
    declares(makes(bytes = 8 * length(items) + 48))  # a call that comes back makes at most so many bytes
    return copy(items)
end
```

- **Why:** a full stack ends a run at an unknown place, and a block of memory without a search needs a size
  ([memory without a search](memory-without-a-search.md#an-arena)). A caller needs a number for both.
- **The compiler computes both numbers itself where it can.** The depth is that of the longest way through the calls. The bytes are the sum of the steps and of the calls, with both sides of an `if`, so the number can be too
  large and never too small. `explain --facts` shows them as `call_depth` and `made_bytes`.
- **A declared depth cuts a cycle of calls,** as a measure does, and it also gives the callers a number. The compiler adds the other methods of the cycle and the depth below it. **Rejected: a declaration of the whole depth,**
  because a new call in a method below would then break the declaration of each method above.
- **The bytes that a call makes, and not those that it holds.** So `!makes` is the same fact with 0 bytes. **Rejected: the most bytes that live at one time.** The run knows them only after a search at each new value.
- **An expression of the arguments is a declaration for the run, and a number is one for the callers too.** The run computes the expression at the start of the call. A caller does not know the arguments of each call, so its
  bytes are unknown, and the cause names the declaration. **Rejected: only a number,** because `copy_items` has none.
- **A declared number counts only where the compiler finds no smaller one.** In a cycle of calls it cuts the cycle, and it counts there in each case. A declared number below the computed one is no error, because the computed
  one can be too large.
- **At level 2 the run ends** at the call that is one too many, and at the end of a call that made more bytes. An exception that leaves the method skips the check of the bytes, as for `!makes`
  ([decision 160](#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument)).
- **Each exact code of a method with type parameters counts on its own,** as in decision [174](#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them). So a method that calls itself with the
  types of a part is in no cycle of calls. **Rejected: one count for all types.** Then the run ends calls that the compiler knows as correct.
- **The same call counts the same bytes in each run.** An array that grows in its place counts as one that moves, and the places of the elements that an array dropped count 0 when it uses them again. Without this rule, the
  number depends on the place of the array, and a run that keeps its history gives another one.
- **The numbers are no part of a summary, and no question keeps them.** The compiler computes them when somebody asks. **Rejected: two fields in the summary,** because a number changes with almost each edit, and each
  caller would then be solved again. **Rejected: a question for each number,** because an edit would compute the numbers of all callers again, also when nobody asks for them any more.
- **Stock Julia checks the depth and not the bytes,** because it makes other values than the language.
- **Cost:** the bytes are unknown for a text, a `copy`, a `push!`, a value in a loop, and behind a call that selects its method. So most methods that make values need a declaration for a number. No declaration says what
  stays after a call.
- **Shown by:** "a run at level 2 ends when more calls of a method wait inside each other than its depth" and "a run at level 2 ends when a call of a method makes more bytes than the method declares" in
  [LanguageTest.jl](../../test/LanguageTest.jl); the tests under "The depth of the calls of a method is the longest way through the calls" and "The compiler says how many bytes a call can make, or
  why it can not" in [QuestionTest.gl](../../test/QuestionTest.gl); and those under "A method declares that it ends, with a depth for the calls of it inside each other" and "A method declares how many bytes a call of it can
  make" in [CheckerTest.gl](../../test/CheckerTest.gl).

## 192. One function of the language calls the system for files

**Built** in part 2 of step 3 of [plan E](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([File.gl](../../compiler/File.gl), [File.c](../../runtime/File.c)), for whole files,
questions about a path and changes of files and folders. **The owner** approved the files as functions of the language and of the library with section 21 of the plan on 2026-12-23. **That it is one function and not a few, and its
form: a proposal.**

```julia
function mkdir(path::String; mode::Int = 511)::String        # a function of the library, with the name of Julia
    check_mode(mode)
    result = call_system(:mkdir, path, mode)                 # a function of the language: a number, or the number of an error below 0
    if result < 0
        throw_file_error(string("mkdir(", quote_name(path), "; mode=", make_octal_text(mode), ")"), result, path)
    end
    return path
end
```

- **`write(path, text)` is a method of the library for a function of the language.** `write` belongs to the language ([decision 181](#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language)), which writes only into an
  `IO`. So a call with a `String` first has no meaning there, and a program can write a method for it, as for `∘` and `|>`. **Rejected:** the method in the text of the language, as the design of the prints planned it. Its exceptions, such as
  `SystemError`, and its helpers belong to the library.
- **Why the run process does the work, and not a `ccall` of the library:** a `ccall` can do all, so nobody knows what it reads. The run process sees each path that passes [File.c](../../runtime/File.c), so it can later write down the
  inputs of a test ([decision 62](#62-a-file-that-a-test-reads-is-an-input-of-its-result)) and give the test a temporary folder of its own. The environment and the programs are no such inputs, because a test reaches
  them only with `declares(outside_effect)`, and then its result can be old. So the library calls C for them ([decision 247](#247-a-program-that-runs-has-a-task-of-the-library-which-waits-for-its-end)).
- **Why one function:** each function of the language costs a name, a check, its facts, its code and an entry of the run process. The written symbol tells the compiler which function of Linux it is, and so the types of the other values.
  **Rejected:** a function of the language for each function of Linux.
- **The rules of Julia stand in the library,** in [file.gl](../../library/library/file.gl) and [path.gl](../../library/library/path.gl): the names, the keywords, the exceptions and their texts. An agent can read them and change them.
- **It is no function of Julia.** The comparison gives stock Julia a `call_system` of its own, so the same code of the library runs there too.
- **The run process makes no value.** It writes an answer into an array of the program, or says how many bytes the answer needs. So the call can not start a search for free memory, and no value moves in it.
- **Limit:** a call that waits, such as the read of a pipe, holds all tasks of the program. Stock Julia with one thread does the same for a file that `open` made.
- **Shown by:** [FileTest.jl](../../test/FileTest.jl), and the random comparison `files`, in which Giulia, stock Julia with the code of the library, and the functions of stock Julia give the same results, exceptions and files.

## 193. A test has files of its own

**Built** in part 3 of step 3 of [plan E](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([TestFolder.c](../../runtime/TestFolder.c), [Summary.gl](../../compiler/Summary.gl)). **The owner** approved the temporary
folder of a test with section 21 of the plan on 2026-12-23: the path that a test sees is the same in each run, and a path of another place ends the run. **The points below are proposals.**

```julia
function test_save()                                         # no `declares(outside_effect)`
    folder = mktempdir()                                     # "/tmp/giulia-test/jl_1", in each run
    write(joinpath(folder, "a.txt"), "text")
    return read(joinpath(folder, "a.txt"), String) == "text"
end
```

- **The kernel keeps the test in its folder,** with `openat2` and `RESOLVE_IN_ROOT`. The probe [closed-folder.c](../../probe/closed-folder.c) tried `..`, links with an absolute name, links with `..`, and links to a name that does not
  exist: each one ended at the root. An open with its close costs 530 ns.
- **The run process follows the links too,** only to find the place that a path names. So a link that leads out of the folder ends the run, and the reason has the place. **Rejected:** only this code and not the root of the kernel,
  because the code can have a fault. **Rejected:** only the kernel, because a link to another place would then lead to nothing, and the test would go on with a wrong answer.
- **All that a test sees comes from the test:** the times from its clock, the inodes from the order of its questions, the size of a folder from a constant, the letters of `tempname` from numbers that repeat. A result of a test that
  the store keeps would else be true for one run only ([decision 14](#14-a-test-result-depends-only-on-the-code)).
- **One more value of a fact.** `FACT_ONLY_FILES` is a no of `!outside_effect` and of `same_result` that only files make, alone or beside a print. A test can have it without a statement, as `FACT_ONLY_PRINTS` of
  [decision 173](#173-a-print-is-an-effect-of-a-method-and-not-of-a-test). Two values and not one, because a test that declares `outside_effect` uses the files of the machine. So its statement gets no warning, and that of a test
  that only prints gets one.
- **A process deletes the folder, and not the test.** It waits until the run process ends in any way. **Rejected:** the process that waits for the test deletes the folder, because a kill of this process leaves it.
- **The depth of the folders costs no open files.** The deletion moves each folder that is not empty up, and the report opens each place by its path. **Rejected:** one open folder for each level. A test can put more folders inside each
  other than a process can open, and then the deletion had no end and the report missed a difference.
- **A test can write 1 GB in all.** `/tmp` can lie in the memory of the machine, and a loop without an end fills it in seconds.
- **The files are a part of what a call did,** so [the report](../package/runtime/fault-report.md#a-test-with-files) compares them at the end of each changed call. **Rejected:** only the values. An edit that writes other bytes and gives the same number then
  has no changed call that gives something else, and the report can only say that the two runs differ.
- **A question about another place is no change,** so it does not end the run: it is [an input](#201-the-record-of-a-test-holds-its-questions-about-files).
- **Shown by:** [TestFolderTest.jl](../../test/TestFolderTest.jl), and the random comparison `files`, which runs the same calls in a test and in stock Julia.

## 194. A tuple of each length has an open type, and the form of a tuple in an open place

**Built** in the first half of part 6.2 of the plan [the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples). **The owner** approved
the design in two halves on 2026-12-23. The points here are decisions of the assistant, and each one is in this design.

```julia
struct Path
    steps::Tuple{Vararg{Step}}
end
function add_step(path::Path, step::Step)
    return Path((path.steps..., step))
end
```

- **`Tuple`, `Tuple{Vararg{Step}}` and `Tuple{Int,Vararg{String}}` are open types.** A value of one of them is the address of an open tuple
  ([decision 151](#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts)). So the search, `===`, `objectid` and the print of a tuple needed no new code.
- **A tuple leaves nothing in the process when its memory is free,** also when no other tuple has its list of types. This is the rule of decision 151, and a path with 1,000 steps makes 1,000 lists of types.
- **One type has one text.** `Tuple{Vararg{Any}}` is `Tuple`, and `Tuple{Vararg{Int,2}}` is `Tuple{Int,Int}`. So two texts of one type are one slot.
- **Two tuples with different counts join in a variable,** to `Tuple{Vararg{Int}}` when all parts have one type, and else to `Tuple`. So `steps = (steps..., index)` in a loop has a type, and `value = (value,)` in a loop
  ends with `Tuple` in place of a type that grows without an end.
- **The parts of `(steps..., step)` have the type that is above all others,** or `Any`. So a list of `Step` with a `Walk <: Step` after it stays a list of `Step`.
- **A place converts no part.** The run process tests the parts with `holds_value`, and for a tuple that Julia changes, such as `(1, 2.0)` for `Tuple{Vararg{Int}}`, the run ends with the reason. No `catch` takes this end.
- **A call selects by the types in such a tuple** as for each other one ([decision 323](#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows)). [Decision 283](#283-the-run-process-gives-the-exact-type-of-a-tuple-when-the-code-asks-for-it) gives `typeof` of it.
- **Rejected:** a value of its own for each length, with the count in the type. The code of a function would then exist one time for each count.
- **Shown by:** [OpenTupleTest.jl](../../test/OpenTupleTest.jl), which compares each form with stock Julia, also with a search at each new value and at each check. Random programs with these types do the same.

## 195. The run process makes a tuple from lists in one call

**Built** in the first half of part 6.2, as [decision 194](#194-a-tuple-of-each-length-has-an-open-type-and-the-form-of-a-tuple-in-an-open-place). **A decision of the assistant** from 2026-12-24.

```julia
(1, steps..., names..., text)
```

- **The code computes the four values,** and gives them to `collect_tuple` of the machine, with a mark at each list. The function counts the parts, takes the memory one time, and copies each part.
- **The lists are read after the last value,** as in Julia. So `(items..., push!(items, 2))` has the new element.
- **When the checker knows each count, there is no call.** `(pair..., 3)` is then a tuple with a known number of parts, whose code reads the parts of `pair`.
- **A list is a tuple, a tuple with names, an array, a text, a character or a number.** The walk over the lists reads the characters of a text itself, so no list needs a copy. [Decision 311](#311--takes-each-value-that-a-for-loop-takes) adds each value with an `iterate`.
- **Rejected: the function that gives the next element of each value,** which a loop over a value of an open type needs. It gives each element as a value of its own, and it finds a part of a tuple from the start. A tuple
  with 1,000 parts would then need about 500,000 steps for each new part.
- **Shown by:** the calls `fail_steps`, `fail_known_steps`, `fail_order` and `run_memory` of [OpenTupleTest.jl](../../test/OpenTupleTest.jl).

## 196. The call that finds no method gives its values to the exception

**Built** in the first half of part 6.2, as [decision 194](#194-a-tuple-of-each-length-has-an-open-type-and-the-form-of-a-tuple-in-an-open-place). **A decision of the assistant** from 2026-12-24.

```julia
try
    draw(value)
catch exception
    exception isa MethodError || rethrow()
    push!(refused, exception.args)          # the values of the call, as `("a",)`
end
```

- **`args` of a `MethodError` is a tuple with the values of the call,** `i` of a `BoundsError` is `(5,)` for an array and `5` for a tuple or a text, and `args` of an `InexactError` is `(Int8, 300)`, as in Julia.
- **`select_method` gives a function of the run process when no method fits.** The code calls it with the values, as it calls a method, and the function makes the tuple and throws the exception. So a call that
  finds its method runs no new instruction, and the code of a selection has no new text.
- **`refuse_call` of the machine gives the same function** for the call of a value that is no function, for a stop in an exact code, and for a keyword that a method does not have.
- **The text of `showerror` for a stop in an exact code comes from the values,** as for each other refused call. The code gives the slot of the block `methods f(T)` of the call, which has the name of the function, and for a conversion the slot of the type. So a new name of the function changes no code. The slot of `typeof(f)` was rejected: its description would bring the code of each method of `f` into the program.
- **The values have the order of Julia,** which calls a method with another name for some operations: `a > b` gives `(b, a)`, because Julia calls `isless(b, a)`.
- **Two differences stay.** Julia adds values of its own to the call with keywords, and a `RoundingMode` to `round`, `div`, `fld` and `cld`. The language gives only the values of the program. The field `f` stays refused.
- **A thrown tuple that nothing catches has the name of its type in the answer,** such as `Tuple{Int64, String}`. The run process writes this name before the print in the text of the fault.
- **Rejected:** the values as arguments of `select_method`. Each call with values of open types would then write them to memory, also the calls that find a method.
- **Shown by:** [ExceptionFieldTest.jl](../../test/ExceptionFieldTest.jl), which compares each field with stock Julia.

## 200. A field belongs to one struct

**Built in [Merge.gl](../../compiler/Merge.gl), [Layout.gl](../../compiler/Layout.gl) and [Thing.gl](../../compiler/Thing.gl)** by section 14 of
[a merge brings single definitions](../../plan/pending/a-merge-brings-single-definitions.md). **The owner** approved both parts on 2026-12-24: the merge asks about a field that two structs get, and the
compiler gives both structs an error. The way to build them is a choice of the assistant.

A use of a field has only the number of the field, so one number can not mean the fields of two structs ([decision 53](#53-an-open-use-of-a-field-keeps-its-name)). An edit gives a field to a second struct only
after the first one is deleted. But a merge could bring both structs together: one branch deletes `Box` and gives its field to `Bag`, and the other one keeps `Box`. The compiler then took one of the two structs
for each use, without a word. A `maintains` of the other struct was not checked, and a read of the field with the type of the other struct could end the run with signal 11.

- **The merge asks.** The struct of the target keeps the field, and the one of the source gets a new field with the same name. This is a conflict with the part `struct`, until an agent gives one of the
  two definitions. A use of the old field in a definition of the source means the other struct then, and it has an error. Only an agent knows which use must change.
- **The field is new before the merge reads the text of the agent.** So a name in this text means the field that the agent saw in the conflict. When the first struct loses the field in the decision, the second one gets
  it back.
- **The text of a decision can give a field of a struct that goes away to another struct.** Such a struct leaves the program only after the merge read the text, because the text can keep it. But the agent saw a
  program without it, and the conflict shows its field with the number, such as `size₅`. So the reader of the text knows the structs that go away
  (`emptied_structs` in [Thing.gl](../../compiler/Thing.gl)). When the text keeps such a struct too, each of the two structs has a field of its own.
- **The compiler gives both structs an error.** A struct with an error has no value, so no test runs with a wrong type. This also holds for a program that an older version stored, and for one that a person wrote into the
  files of git.
- **The input `ASK_SHARED_FIELDS` has the other structs of a field,** by the number of each struct. It is empty for a usual struct. The binder gives it when a second struct gets a field, so nobody
  searches the program for it.
- **One definition repairs the program.** A field without a number in the text of a struct is a new field when another struct has it too.
- **Rejected: a field that belongs to more than one struct.** Each use would need all structs of its field, and a new name for the field of one struct would change the other one.
- **Rejected: the structs go away before the merge reads the text.** A struct that the text brings back would be another thing then, and each use of it in the target would have an error.
- **Rejected: a search for the structs of each field when a program is loaded.** It reads the users of all fields. The input costs nothing until a field has two structs.
- **Rejected: a question for each field.** A layout would ask one question more for each field. Now it asks one for each struct.
- **Rejected: the merge gives the new field without a question.** The errors of the uses would stand in the answer, but no line would say why.
- **Shown by:** "a field that one branch gave to another struct" in [MergeTest.jl](../../test/MergeTest.jl), "a field of two structs is an error in both" in [BinderTest.jl](../../test/BinderTest.jl), "a stored program with one
  field in two structs has errors, runs no test, and one definition repairs it" in [NewServerTest.jl](../../test/NewServerTest.jl), and the comparisons `merges` and `program-merges`, whose random edits give the
  field of a deleted struct to another one.

## 201. The record of a test holds its questions about files

**Built** in part 4 of step 3 of [plan E](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([Input.c](../../runtime/Input.c), [TestRun.gl](../../server/TestRun.gl)). **The owner** approved with section 21 of the plan on
2026-12-23 that nobody declares an input, that a test reads a copy, and that a command sends the folder of the agent. **The form of the record and the points below are proposals.**

```julia
function test_person()
    return filesize("person.json") == 2              # the record has the name `input getsize person.json` with the key `2`
end
```

- **A question is one more name in the record,** beside the functions that ran. The key of a function is the answer `ASK_CODE`, and the key of a question is the answer of the machine. So the store has no new table, and the search for a kept
  result has no second way. **Rejected:** a table for files with their time and size. Two tests can ask for different parts of one file, and the time is no proof of the bytes.
- **The run process knows each input,** because each path passes one function ([decision 192](#192-one-function-of-the-language-calls-the-system-for-files)). **Rejected:** a word of the program that says that a function is an input. A
  wrong word would keep a wrong result.
- **One function asks the machine for both,** the test and the server that looks at a kept result. Two functions could give two keys for one answer.
- **Three narrow questions,** `getmode`, `getlinkmode` and `getsize`. A `stat` also gives the time of the file. With `stat` alone, a test that calls only `isfile` runs again after each write of the file. **Rejected:** a `stat` whose
  answer notes which numbers the program reads, because the numbers lie in an array of the program.
- **`openread` stands beside `open`,** because the compiler does not know the flags of `open` in each call. So a method that only reads files has no effect outside.
- **BLAKE2b with 256 bits, and not SHA-256.** Measured on 2026-12-24 for 100 files with 100 KB each: 0.3 ms for the reads alone, 7 ms with BLAKE2b in plain C, 25 ms with SHA-256 in plain C, and 6.2 ms with the instructions of the
  processor for SHA-256, which not each processor has. The plan allows 20 ms.
- **A question with two answers in one run** stands in the record with both. So a file that changed during the test gives a result that no later request can use. **Rejected:** the first copy for each later read. A test that waits for a
  change of a file would then wait until its limit.
- **Limits:** 1 GB from files, and 16 MB of questions. A file in `/proc`, `/sys` or `/dev`, a pipe and a socket end the run, because they give something else at each read.
- **What `explain` can not say yet:** when only a file changed, no program of the history passes with the file of now. The report then says that no version passed, and it does not name the file.
- **Shown by:** [TestInputTest.jl](../../test/TestInputTest.jl): 14 steps with changes of functions, of files and of the agent, in both servers; and the random comparison `repeats`, in which each run of a test gives the same values in the same
  order.

## 202. A request that gives a program to an instance gives it a row first

**Built** in step 1 of [the plan](../../plan/done/a-command-tells-the-truth-beside-another-one.md) ([Instance.gl](../../server/Instance.gl), [Collect.gl](../../server/Collect.gl)). **The owner** asked on 2026-12-24
for the repair. **The form is a proposal.**

An instance is a process, and only this process knows its program. `collect` asks each instance and then deletes the other programs. A request can start an instance, give it another program, or copy it between
the question and the deletion. Without a rule, `collect` deletes the program that the instance runs, and its variables are lost.

- **A row in `kept` comes before the program reaches the instance,** in the transaction that finds or stores this program. So no state of the store has the program without its row.
- **The rows go away when no such request runs.** The shared lock of the folder `instances/` says it, and the system frees the lock at the end of a process. So a request that dies needs no repair.
- **`collect` never waits for the lock alone.** Requests about instances can follow each other without a gap. `collect` then keeps some programs more until a later one.
- **A `collect` that sees a new row begins again,** because it did not look which code and which results this program needs.
- **Rejected: a row with the number of the process of the instance.** The backup takes the place of an instance after a request that failed, and it has another number.
- **Rejected: `collect` holds one lock against all requests about instances.** An instance can run code for minutes, and `collect` would wait for it, or the requests would wait for `collect`.
- **Rejected: `collect` asks the instances again in its transaction.** An instance can wait for the store then, and each of the two waits for the other one.
- **What it costs:** one short transaction for a `copy-instance`, an `exchange-instances`, and a `start` whose program the store has.
- **Shown by:** "an instance keeps its program when it gets it beside a collect" and "the row of a request about an instance goes away with the first collect that no such request is beside" in
  [CollectTest.jl](../../test/CollectTest.jl).

## 203. `ismutable` and `isbits` ask for the type of a value, and give the answer of Julia

**Built** on 2026-12-24, before step 6 of [the plan of the operations](../../plan/pending/an-operation-is-a-call-of-a-function.md#9-questions-about-types), because the cells of the editor use both functions
([Checker.gl](../../compiler/Checker.gl), [Description.gl](../../compiler/Description.gl), [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [ShownValue.h](../../runtime/ShownValue.h)). **The owner** ordered the two functions
on 2026-12-24. The points below are proposals of the assistant. [language.md](../package/compiler/language.md#the-two-questions-about-the-type-of-a-value) has the rules for a program.

- **They are functions of the language and not of the library,** because only the compiler and the run process know the type of a value.
- **The answer is the one of Julia, also where the value of Giulia has another form.** A text is a value that can not change, and `ismutable("a")` is `true`, as in Julia. The cells need this answer: they keep a scope
  in a `WeakRef` when it is `true`.
- **The code has a constant for an exact type.** For a value of an open type, it asks `describe_value` of the run process, which has the kind and the fields of each type for the print. So the two functions need no new
  entry of the run process.
- **`Base.Condition` and `IOContext` are structs that can change only here,** and `ismutable` is `false` for both, as in Julia. The description of a type has a word for the start of `objectid`, which a struct that can change does not
  use. It is 1 for these two types.
- **A tuple and a closure are walked by their values,** because Julia makes the type of a tuple and of a closure from the types of its values. The code tests each part whose type only the run knows.
- **A struct counts with the types that the program wrote, and a closure in it by its values.** No program can write the type of a closure, so a field has it only from a type parameter, as `value::T` in `Box(() -> x)`. In Julia, this `T` names the
  type of the value in `x`. Here it does not, so the walk goes on into the struct when a field has such a closure in it. **Rejected:** `false` for each struct with such a field. A cell of the editor that holds it then compares it in another way than in Julia.
- **An open value makes the fact `exact_types` a no,** as in `objectid`, because the answer costs a call of the run process. No other fact changes: the functions read no field that can change, make no value and throw nothing.
- **Rejected:** the answer from the form of the value in Giulia. Then `ismutable("a")` is `false`, and the same program takes another way in Julia.
- **Shown by:** [ValueTypeTest.jl](../../test/ValueTypeTest.jl), which compares each kind of value with stock Julia: in the function that makes it, in a method with a type parameter, and in the place of an open type;
  and the comparison `prints`, which asks both questions about values of random types.

## 204. The functions for arrays are code of the library, and two forms of the language

**Built** on 2026-12-24, as a part of [part 5.2](../../plan/pending/the-language-gets-the-values-of-julia.md#what-the-first-half-of-part-52-found) of the plan of the values, before the ranges and the lists from a rule
([array.gl](../../library/library/array.gl), [function.gl](../../library/library/function.gl), [order.gl](../../library/library/order.gl), [Reader.gl](../../compiler/Reader.gl), [Checker.gl](../../compiler/Checker.gl),
[OpenOperation.gl](../../compiler/OpenOperation.gl)). **The owner** ordered the functions of the cells for arrays with an exact type of the items on 2026-12-24. The points below are proposals of the assistant.
[library.md](../package/library/library.md#the-functions-for-arrays) and [language.md](../package/compiler/language.md#the-places-of-an-array) have the rules for a program.

- **`isempty`, `any`, `foreach`, `findfirst`, `resize!`, `empty!` and `sort!` are ordinary code of the library** with type parameters, so the compiler has no rule for them. A program that does not call them pays nothing.
- **`item in items` is a call of a method of the program,** with the rule of `x |> f` in [decision 189](#189-two-signs-are-operators-without-a-meaning-in-the-language). The library has the method for an array. So a set of the program
  gets its own `Base.in`, as in Julia, and a value of an open type finds the method when the program runs. It is the open operation 42.
- **`in` asks `other == item`,** in this order, as `any(==(item), items)` of Julia does. Two values without an own `==` are equal when `===` says it. In Julia, a comparison with `missing` can give `missing`. The language has no
  `missing`, so the method gives a `Bool`.
- **`eachindex(items)` of an array behind the `in` of a `for` is a form of the language,** as `first:last` is. The compiler writes the loop of `1:length(items)`, with one read of the array. Each other use is a call of a method
  ([decision 237](#237-a-range-is-a-struct-of-the-library-and-a-loop-that-only-counts-makes-none)).
- **The types of the item and of the array are exact.** A call with an open value can not reach a method with type parameters yet ([decision 174](#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)). A method `in(item::Any, items::Vector{T})` does not
  help, because the rule asks all values of the call.
- **`findfirst` takes only a `Function`,** as the one of Julia. `any` and `foreach` take each value that can be called.
- **`resize!` makes an array longer when its items are only bits,** and each new place has the value 0. The owner approved this on 2026-12-29, because the package JSON makes its list of bytes longer with it. Julia gives any bits there, so no
  right program can see a difference. An array of texts, structs or open values can not become longer: the language has no step that adds a place without a value to an array, and `push!` needs an item.
- **`resize!` to a shorter array first gives a place without an item some value of the array,** because `pop!` reads the item that it removes.
- **The keywords `lt` and `by` of `sort!` are open values,** because the value of a keyword gives a type parameter no type. So each comparison with `by` or `lt` puts its items into boxes. A sort of 200,000 items with
  `by` takes 150 ms, where Julia takes 15 ms. The cells sort a few dependencies at a time. The type parameters of keywords make this better, and not a second sort. Without `by` and `lt`, the same sort gets the exact value `Forward` or `Reverse`
  ([decision 329](#329-an-order-is-a-value-with-a-plain-name)), and its code has no box.
- **Rejected:** `eachindex(items)` as an array of the places. It makes an array for each loop, and `eachindex(items) == 1:length(items)` is `true` in Julia. Also rejected: `in` as a function of the language with a rule for arrays, because then a program can
  not add a method for its own set without one more rule.
- **Cost:** the numbers of the names behind `isbits` moved by one.
- **Shown by:** [ArrayLibraryTest.jl](../../test/ArrayLibraryTest.jl), which compares each function with the one of stock Julia for random arrays, with the calls of the cells, and with functions that change the array during the walk;
  [OpenOperationTest.jl](../../test/OpenOperationTest.jl); and the comparisons `reader`, `printer`, `operations` and `language`, whose random programs have own methods of `in`.

## 205. A loop over a value of the program calls `iterate`, and each other loop stays as it is

**Built in [Iteration.gl](../../compiler/Iteration.gl)** by part 3 of step 4 of the [plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#loops-pairs-and-hash). **That `for item in items` calls the `iterate` of the program:
the owner approved the design on 2026-12-22, and asked for the loop on 2026-12-24. The points below: proposals of the assistant.** [language.md](../package/compiler/language.md#a-loop-over-a-value-of-the-program-iterate) has the rules for a program.

- **The type of the value decides,** and not the methods of the program. A loop over a value whose type is of the program calls `iterate`, and without a method it is an error. A loop over an array, a range, a text or a tuple calls nothing, so its code and its
  cost stay, and no edit can change what it means. A value of the type `Any` could be both, so it needs a test with `isa` first.
- **The checker writes the loop as its meaning in Julia:** `next = iterate(items)`, `next !== nothing`, `next[1]`, `state = next[2]`, and `next = iterate(items, state)`. These five parts are nodes as those of a text. The check, the facts, the selection of the methods and the code read them with
  the functions that they have for each call. So the loop has no rule of its own for an exception, for a method that reads a scoped value, or for a call that never comes back.
- **The parts stand in the place of the values of the loop,** in a list that ends with the node of the values. All parts have the number of the loop, so an error, a stop and a call that waits show the text of the loop. The numbers of the nodes grow from child to child, and the
  search for a node by its number needs this.
- **The state has a variable of its own,** which gets its value before the body, as in Julia. A tuple with one part then ends the loop before the body of its pass, and not after it.
- **The type of `next` grows with the passes.** The state that the second method gives can have another type than that of the first one. The checker joins the types and checks the second call again, until nothing changes. This comes before the check of the body,
  because the body can not change `next`.
- **Two tuples of one size join part by part,** when they are results of one open call or of the two calls of a loop. `Tuple{Int,Int}` and `Tuple{Int,Link}` give `Tuple{Int,Any}`. The two values of a variable join to `Tuple`
  ([decision 194](#194-a-tuple-of-each-length-has-an-open-type-and-the-form-of-a-tuple-in-an-open-place)). A loop over an abstract type needs more: the state of each struct below it has another type, and the element would lose its type with it.
- **Each call gives `nothing` or a tuple.** When only the run knows the count of parts, as for `Tuple`, a value with fewer than two parts throws a `BoundsError`, as in Julia. Another result is an error of the edit. Julia reads the two fields of each value with `getfield`, so the array `[1, 2]` gives its memory and its size there. No method means this.
- **`iterate` of an array, a text and a tuple is a tree of the language,** as `==` of two arrays. A struct with an array or a text gives its loop to this value with it, as ten of the 19 methods of the editor do. The state is the next index.
- **Such a loop has no known last pass.** A rule for a state that grows, such as an index, could show an end for some loops. No program asks for it yet.
- **`a, b = items` and `f(items...)` with a value whose type only the run knows call one function of the language,** `%list_elements(items, count)`, which walks with `iterate` and gives an array. The run process then walks through this array as through each other one. The code asks the run process
  first, as a loop does, so a value without an own `iterate` makes no array. The node of the statement holds the call only when a method of the program can take the value, so an edit of `iterate` checks these statements again. The result type `Any` is written, so an `iterate` that itself has `a, b = value`
  makes no circle of result types. No message names the function, because nobody writes it. The cost is one question to the run process. In a loop with a list of two elements, `f(items...)` takes 2.7 % more time, and `a, b = items` with an array 2.3 %.
- **Rejected: the loop of `iterate` in the code of each `a, b = items`.** It would give `a` its value before `b` is asked, as in Julia, but each such statement would have two more calls that select their method in the run.
- **Rejected: a call of `iterate` from the run process.** The run process calls no method of the program for a statement, so the facts and the blocked tests would not know this call.
- **Rejected: a loop that calls `iterate` for each value.** Each result that can be `nothing` is a tuple in memory of its own, and the loop over an array makes no value.
- **Rejected: a change of the text by the reader.** The reader does not know the type of a value, and `show` gives the text of the agent.
- **Shown by:** [IterateTest.jl](../../test/IterateTest.jl), in both kinds of code against stock Julia, and "each form that reaches an own `iterate`" in [OwnComparisonTest.jl](../../test/OwnComparisonTest.jl). "an edit of `iterate` runs the tests with a loop over its values" in [OperationServerTest.jl](../../test/OperationServerTest.jl) has the edits. A part of
  the loops in the random programs of the comparisons calls `iterate`.

## 206. An empty field is the address 0, and only a field that a `new` leaves empty has a check

**Built in [Layout.gl](../../compiler/Layout.gl), [LlvmText.gl](../../compiler/LlvmText.gl), [FieldName.gl](../../compiler/FieldName.gl) and [Machine.c](../../runtime/Machine.c)** by step 7 of
[a field is found by its name](../../plan/pending/a-field-is-found-by-its-name.md#18-the-design-of-the-fields-without-a-value). **The owner** chose on 2026-12-24 that the language allows a field without a value, as Julia does, and
approved the design with its differences from Julia. The points below are proposals of the assistant, approved with the design.

```julia
mutable struct Cell
    value::String
    is_valid::Bool

    function Cell()
        cell = new()                     # `value` is the address 0
        cell.is_valid = false
        return cell
    end
end
```

- **The address 0, as for [an element of an array](#153-an-element-without-a-value-is-the-address-0-and-each-read-of-an-address-checks-it).** The search for free memory skips it, and an object gets no larger. A number is 0, where Julia gives any
  bits, so a program has the same result in each run.
- **The layout holds how many of the first fields always have a value:** the least number of values that a `new` of the struct gives, as in Julia. Only a read of a later field has the check. So a program whose `new` fills all fields has the same
  machine code as before. An element of an array has no such number, because the type of an array does not say who made it.
- **A read whose object has an open type** compares the address in the run process, because only the run knows the struct.
- **A `struct` that can not change must fill each field that is or holds an address.** Such a value lies in the array or in the object that holds it, and its first address tells whether the element has a value. An empty first field would look like
  an element without a value.
- **A `new` that leaves a field empty is a change of the object for its `maintains`,** and no finished value. The run checks the condition at the end of the method, after the method filled the fields.
- **An update of an instance** refuses an old value that can have an empty field which each `new` of the newer program fills, because the new code reads this field without a check.
- **Cost:** 2 instructions for each read of a field that can be empty: 15.06 against 13.06 in a loop over 1,000 cells. Stock Julia has the same check, with 12.03 against 10.03. The machine code of the 2,884 methods of the compiler from before
  this step has the same bytes.
- **Rejected: a mark in the program,** as `value::Union{Nothing,Some{T}}`. The owner chose the other way: cells are read a lot, and much code of Julia uses the empty field.
- **Rejected: a check at each read of an address in a field.** Each program would pay for a form that few structs use.
- **Rejected: a bit for each field that says whether it has a value.** An object gets larger and a write slower, and the address 0 says the same.
- **Rejected: a union with `Nothing` as the type of the field.** `isdefined`, `fieldtype` and the calls that get the value would give other results than in Julia.
- **Shown by:** [EmptyFieldTest.jl](../../test/EmptyFieldTest.jl), also with a search for free memory at each new value and with a cell that has the form of `ReactiveCell`; the tests of the checker in [CheckerTest.gl](../../test/CheckerTest.gl); and
  the comparisons `language`, `memory` and `proof`, whose random structs have a `new` that leaves fields empty.

## 207. A read and a write say their kind of memory

**Built in [LlvmHelper.gl](../../compiler/LlvmHelper.gl)** and at each place of the compiler that writes a read or a write of an array or of a field, by
[the plan of the measures](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#239-the-probe-of-the-notes-about-writes-and-reads). **The owner approved it on 2026-12-24,** after the probe. The points
below: proposals of the assistant. [machine-code.md](../package/compiler/machine-code.md#the-kinds-of-the-memory) has the kinds.

- **Four kinds:** the header of an array, an element, a field of an object, and the mark of a function. LLVM then knows that a write of an element does not change the length of an array.
- **Why:** a loop read the length and the address of the elements again after each write. `Fannkuch` needs 12 % fewer instructions, `Bodies` 4 % and `Quicksort` 3.5 %.
- **The rule that it needs:** a piece of memory changes its kind only behind a call that LLVM does not know, or behind an instruction that LLVM sees as a write of all of the memory. Today only the search gives memory back.
- **Rejected: more kinds,** for numbers, floats and addresses in elements and in fields. No program of the measure got fewer instructions.
- **Rejected: a kind for each place of the memory.** A value that the code does not know well, such as the memory of C or a box, has none. Such a place can touch each kind, so it is always right.
- **Limit:** a wrong kind gives a wrong result without a fault. So the test names the kind of each read and write of each form. Three wrong kinds, put in by hand, failed in both parts of the test.
- **Shown by:** [MemoryKindTest.jl](../../test/MemoryKindTest.jl): the kinds in the text for LLVM, and a program that writes an object with one name and reads it with another one, against stock Julia.

## 210. One function without machine code takes the result only from the tests that reach it

**Built** in step 3 of [the plan](../../plan/done/a-command-tells-the-truth-beside-another-one.md) ([Code.gl](../../server/Code.gl), [TestRun.gl](../../server/TestRun.gl), [Code.jl](../../src/Code.jl)). **The owner** approved the
answer on 2026-12-24: it names the function, only the tests that reach it have no result, and the good machine code stays.

- **A copy writes each block when it is ready, and the place of a function before it compiles the function.** So a place without a block names the function with the fault, also when LLVM ends the process without a
  word. The number of the blocks alone does not say it, because the copies take their functions from one list ([decision 258](#258-the-compile-processes-take-their-work-from-one-list)).
- **A new copy goes on after the function.** A copy that ends before LLVM is ready gives no function a block, and no new copy starts, because it would end in the same way.
- **The tests are in `blocked`,** as the tests behind an error of the program, so an agent finds the function in the same place. The field `error` in front of the results says that the fault is one of the server.
- **Such a test breaks the setting `tests` of a branch,** because nobody knows its outcome.
- **Tests can reach a function only together.** One test has the type `Box` as a value, and another one calls a type that only the run knows, so together they reach the constructor of `Box`. When no test alone reaches the
  function, the tests run in two halves, and each half goes the same way again. One test reaches the same functions as its run, so this ends. No test needs the function then, and the answer names no fault.
- **The store keeps nothing about the fault.** The next request tries again.
- **Shown by:** "a function without machine code takes the result only from the tests that reach it" in [NewServerTest.jl](../../test/NewServerTest.jl) and in [ServerTest.jl](../../test/ServerTest.jl), "a process of the server that
  gets SIGKILL stops only its own work", and `test_function_without_machine_code_that_tests_reach_together` in [CodeFaultTest.gl](../../test/CodeFaultTest.gl).

## 211. A test file has a limit, and the sum of all files has none

**Built** in step 1 of [the plan of the limits](../../plan/pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md) ([TestFiles.jl](../../test/TestFiles.jl),
[check-test-files.sh](../../test/check-test-files.sh)). **The owner**, on 2026-12-24: one test file has a limit, and one job on GitHub has a limit of 10 minutes of tests, in place of a limit for the sum of all
files. The limit of the jobs is **built** in step 2 ([share-work.jl](../../.github/share-work.jl)), and **the owner** set at most 40 jobs for an entry on 2026-12-30. **Proposals of the assistant**, approved with the plan: the rest.

- **Why:** each feature of the language adds tests, so a limit for the sum breaks again and again. In two days, 14 files moved out of the sum, and it still grew from 103 to 136 % of its limit. But nobody waits for the sum.
  An agent waits for the files that its change reaches, and a land waits for the longest job.
- **A file has 429 G instructions, and `CloneTest` has 490 G,** because it compiles the whole server and grows with it. The owner set the 490 G on 2026-12-25. The files that run the compiler or the server as a program copy [a prepared store](#321-the-test-files-that-hold-the-server-copy-one-prepared-store), which has a limit of its own. The limit counts instructions in user mode, because the clock moves with the work of other sessions: the same files took 60 to 116 s on one day. Only the
  owner changes a limit.
- **The line of a file shows its share of its own limit,** so an agent sees how near it is.
- **One job each day checks the limits on `main`,** because GitHub can not count instructions. It stops no land. A finding names the files that grew and the lands since the last check, and the session whose land made the
  file too expensive makes room. All files run one time, and the job has 60 minutes: with two runs of all files, the check reaches a limit of 30 minutes and gives no result. The owner decided it on 2026-12-30. A file over its limit runs one more time, because the first run of new code also pays for the work of Julia to compile it.
- **The jobs share their work by the times of the last runs.** Each green run keeps the seconds of each work, and the next run takes the median of the last five. **Rejected:** a table in the workflow. It was old after
  two days, and jobs with 450 s in the table needed up to 1,160 s.
- **One job builds the package and the server for all jobs of a run.** Each job made them again, which was a fifth of the machine time. Julia makes its files for the processor of the machine, so all jobs set
  `JULIA_CPU_TARGET` to `x86-64-v3`, which each machine of GitHub has. The machine code of Giulia has the processor in its key, so a job on another processor makes it again. **Rejected:** the prepared store in this build. Only one job uses it, and all others wait a minute more.
- **The test files come first, and the first red job ends the land.** **The owner**, on 2026-12-30: "yes, test files first and stop at the first red job". In nine of 15 red runs the first red job had test files, and a land waited for the end of the run,
  about 10 minutes after the first red job. The random comparisons wait for the test files, because GitHub starts the jobs of a run in an order of its own. The comparisons with stock Julia by commands use no build, so they run beside it. The price: the
  run of an entry shows only its first fault. In the run of a branch `queue/test-<name>`, which never lands, a red work does not end the other works of its job, a red job does not end the others of its group, and the random comparisons start also after a red test file. A round has 18 jobs, and not 20: with 20, one job waited for a machine that another repository used, and all jobs of the next round waited for this job. **Rejected:** the workflow stops its own run. It then needs the right to change all runs of the repository, and code of a test could use it. So [land.sh](../../.github/land.sh)
  stops the run. It takes the login of the owner of the repository from `gh` for this one command. **The owner** allowed it on 2026-12-30. Without this login, the jobs that work go on to their end, and no job starts new work.
- **The sum stays in the table of the check and in each finding,** so that a jump is seen, such as a file that costs two times more after one land.
- **A finding names each comparison that makes fewer rounds before a land** than at the last finding. A smaller count is allowed, but it makes the check before a land weaker.
- **Rejected:** a limit for the sum, which was 60 s with 8 free cores. It cost decisions of the owner and work of the sessions, and made no wait shorter. A share of this old limit for each file, because the number says
  nothing about the limit of the file.
- **Cost:** a file that reaches its limit can be divided, so the work of all files can grow. Only the time and the number of the jobs on GitHub stop this growth. A file can be over its limit on `main` for one day.
- **Shown by:** [WorkersTest.jl](../../test/WorkersTest.jl) for the count and the limits, and [LandTest.jl](../../test/LandTest.jl) for the check of each day.

## 212. A write to an open file goes to the file at once

**Built** in step 3 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([stream.gl](../../library/library/stream.gl)). **A proposal of the assistant.** `write` and `print` into an `IOStream` call the
system each time, and `flush` does nothing. Julia collects up to 32,768 bytes and writes them at a `flush`, at a `close`, when the array is full, or at the end of the program.

- **Why:** a file that nobody closes loses nothing. Giulia runs no code of the program at the end of a run, so bytes that wait in a value of the program would be gone.
- **What a program sees:** another read of the file finds the bytes before a `flush`. Each other result is that of Julia.
- **The cost:** 300,000 calls of `println` with 21 bytes each need 53 ms, and 16 ms in Julia. A program that writes many short parts can write them into an `IOBuffer` first.
- **Rejected: a buffer in the `IOStream`,** as long as nothing writes it at the end of the run, and when the run stops at an exception or at Ctrl-C.
- **Possible later: a buffer in the run process,** which knows each end of a run. It needs a new call of the system and no change of a program.
- **Shown by:** [StreamTest.jl](../../test/StreamTest.jl), and the random comparison `files`.

## 213. `collect` keeps the code file while an instance lives

**Built** in [the plan](../../plan/done/an-instance-takes-new-code-after-a-collect.md) ([Collect.gl](../../server/Collect.gl), [Code.gl](../../server/Code.gl)). **The owner** agreed on 2026-12-24 to the
work. **The form is a proposal.** `collect` deletes the rows of the blocks that nobody needs, and the bytes of these blocks stay in the file as long as an instance lives. The first `collect` without an
instance writes the new file.

- **Why:** an instance has one code file in its memory from its start, and it knows its functions by their places there. A new file has other places, so new code would not fit the
  instance. The agent would lose the variables of the instance after the `collect` of any other agent.
- **An instance lives** when it answered `collect`, or when a request gives it a program now. The rows of
  [decision 202](#202-a-request-that-gives-a-program-to-an-instance-gives-it-a-row-first) say the second one, so an instance that starts beside a `collect` keeps its file too.
- **New code goes to the end of the file.** A request can start in an instance after the instance answered `collect`. Then `collect` deletes the rows of the code that this request runs. So the place
  behind the last row is not free: new code there would end the instance.
- **`collect` compares the size of the file with the blocks of the store,** and not only with its own work. So the space of an earlier `collect` goes away when the last instance ended.
- **The field `unused_code`** of the answer has the bytes that wait and the names of the instances. An agent can then stop an instance that nobody needs.
- **Rejected: the instance takes the new file beside the old one.** Each entry of its table then needs the file of its place. This is the way for an instance that lives for days
  ([the plan of the live program](../../plan/pending/a-live-program-takes-a-changed-struct.md), decision 14), and this decision does not prevent it.
- **Rejected: `collect` is refused while an instance lives.** One forgotten instance would keep the old programs of all agents.
- **Rejected: the lock of the code file says who uses it.** Each request holds this lock too, so a `collect` beside a test would keep the file without a need.
- **What it costs:** the disk space of the unused blocks, as long as an instance lives.
- **Shown by:** "an instance takes new code after a collect, and the first collect without an instance makes the file small" and "a request that runs in an instance beside a collect keeps its code" in
  [CollectTest.jl](../../test/CollectTest.jl), and the random comparison `instances`, which makes a `collect` before some requests.
- **A type keeps its description in an instance.** No program needs a type that came with a request, so `collect` deletes the row of its description, and the next request that names the type makes the
  block again at another place. A value of `DataType` is the address of the description, so with a second one `kind === Small` would be `false` for a value of the instance. The instance compares the
  bytes: when the new block of a type is equal to the one in its table, the table keeps the old address (`choose_block` of [InstanceRun.c](../../runtime/InstanceRun.c)). **Rejected:** `collect`
  keeps the rows of the types that an instance has. A request can bring one more type after the instance answered `collect`. "a type that an instance holds as a value stays the same type after a collect" in
  [CollectTest.jl](../../test/CollectTest.jl) shows it.

## 216. A question about a type has the answer of Julia, and the run process has the names and the lists

**Built** on 2026-12-24 in step 6 of [the plan of the operations](../../plan/pending/an-operation-is-a-call-of-a-function.md#9-questions-about-types)
([TypeQuestion.gl](../../compiler/TypeQuestion.gl), [TypeQuestion.h](../../runtime/TypeQuestion.h)). **The owner** approved the functions with the plan, chose `list_argument_types` as one function that gives the types with a method, and
ordered this part on 2026-12-24. The points below are proposals of the assistant. [language.md](../package/compiler/language.md#the-questions-about-a-type) has the rules for a program, and
[machine-code.md](../package/compiler/machine-code.md#a-question-about-a-type) the code.

- **The compiler answers for a type that it knows,** and the run process reads the description of each other type. So a branch such as `if T <: Number` is no code in an exact code of another type.
- **No block of code holds a name.** `nameof(Label)` asks the run process too, which has the names of now, and the record of a test gets the row `name Label`. So a new name compiles nothing, and repeats the tests that asked for it.
- **A list of types is a slot that only the run process reads,** `below Item` or `arguments get_extensions(1)`, as the block `methods width(Item)` is. A caller holds only the number of the slot. So a new type or a new method compiles its own
  code and the list, and no caller, and it repeats the tests that read the list.
- **A new input of the compiler, `ASK_SUBTYPES`,** has the types whose definition names a type as the one above it. Without it, the list `below Item` needs a search in all types, and each new struct computes each list again.
- **A type that only the run knows** has no slot in the code. The process goes to its list from `below Any`, along the types above it. A list names the lists of the abstract types in it, so the code needs no table of all types.
- **The order is the one of the names,** as in Julia. The process sorts, because it has the names of now, and a list in the store has none.
- **The function of `list_argument_types` is one that the compiler knows,** and the place is a number in the text, because the slot needs both.
- **The type of a function has a name with `#`,** as in Julia: `nameof(typeof(width))` is `Symbol("#width")`. **The owner** decided on 2026-12-28 that the type of a closure has a stable name of Giulia, such as `#closure 2 of make_page`: the number of the
  closure and the function that holds it. *This is another name than in Julia,* whose made names have numbers that change with the definitions before the closure and with the session. **Rejected:** a copy of these numbers, because no program can depend on them in
  Julia either. The name comes from the text that `string(typeof(f))` gives, so a program that does not ask has the same code.
- **A type that is no value ends the run,** and no question gives a wrong answer for it: `Box` without its braces in a list, a union, and a type parameter of a method. The same holds where Julia has a type that the language does not have, as in
  `supertype(Vector{Int})`.
- **`isbitstype(T)`** came on 2026-12-25 by an order of the owner, for a test of the cells of the editor. `isbitstype(typeof(value))` is `isbits(value)`. In Julia, the type of a closure names the type of the value in each of its
  variables. Here, the type of a closure does not say it for a variable of an open type, so the question has no right answer for such a closure. It is an error of the edit, or ends the run.
- **`get_type_without_braces(T)` gives `Box` for `Box{Int}`,** in place of `Base.typename(T).wrapper`, because the copy of a document in the editor asks for this type, and the language has no value for a `TypeName`. The answer has the type `Type` when
  only the run knows `T`, because it can be `Label` or `Box`. The name says what the function does. *Rejected:* `get_type_family`, because the compiler, which is a program of the language, has a function with this name.
- **Rejected:** a constant list in the code of each caller. Then each new type compiles the callers of `subtypes`.
- **Rejected:** a search in the program table by the run process. It would find types that the program does not have any more, and the record of a test could not say what it read.
- **Shown by:** [TypeQuestionTest.jl](../../test/TypeQuestionTest.jl), which compares each question for 60 types with stock Julia, for a type in the text, for `typeof` of a value and for a type of the run.
  [TypeQuestionServerTest.jl](../../test/TypeQuestionServerTest.jl) counts the blocks and the tests of each edit in both servers, and asks in an instance and in an executable. The comparison `prints` asks about pairs of random types.

## 218. A set holds its keys, and an index without a type parameter holds their hashes

**Built** on 2026-12-24, as part 4.1 of step 4 of [the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#idset-comes-first) ([set.gl](../../library/library/set.gl)). **The owner** approved the design with this form of the index
on 2026-12-24, and ordered the build. The other points are proposals of the assistant. [library.md](../package/library/library.md#the-sets) has the rules for a program.

- **`IdSet{T}` is ordinary code of the library,** so the compiler and the run process have no rule for it. It needs `===`, `objectid`, and own methods with type parameters for `push!`, `in`, `length` and `==`.
- **The search works with hashes and numbers only.** Only the comparison of the two keys has open types, when the run knows the type of the key. `Set`, `IdDict` and `Dict` use the same index.
- **A place holds the tag of a key:** its number in the low bits, and the high bits of its hash. The count of the places says how many bits are low, and no number of a key needs more. So a search reads the places and the keys, and no list of hashes. The list of the hashes
  is for a growth and for a remove, which then need no `hash` of a key. In the measure, a look up in a dictionary with 10,000 texts needed 14.8 ns with tags and 18.8 ns without them.
- **A search is one pass over the places** up to an empty one, so many keys with one hash cost each search one pass and not one pass for each key.
- **The hash of an object is a mix of its number** (`make_object_hash`). A run gives its objects the numbers 1, 2, 3 and so on ([decision 98](#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)).
  Numbers without a mix would fill one row of places without a gap, and a search for another object would read this row to its end. In the JSON editor, a walk through 6,000 objects then compared 28 keys for each search, and one key press with this walk needed
  3.5 ms in place of 1.1 ms (measured on 2026-12-26).
  The mix has a cost for a search that finds its key: with 10,000 objects made one after the other, `push!` or `in` needs 21 ns in place of 13 ns, where stock Julia needs 32 ns. A search for another object needs 15 ns in place of 1,256 ns.
  Two programs of the measures keep both sides: a round of `SetHits` with 10,000 `push!` and 10,000 `in` needs 6.4 M in place of 5.4 M instructions, and a round of `SetMisses` with 10,000 searches for other objects needs 1.7 M in place of 475 M.
- **A change of this hash needs a change of the fields of `IdSet` and `IdDict` too.** An instance keeps its tables over an update, and a search with another hash would not find their keys. An update refuses a value of a struct whose fields changed, so it names the place of
  such a table and changes nothing. A person then keeps the contents in another form, forgets the variable, updates, and makes the table again, or starts the instance again
  ([instance.md](../package/runtime/instance.md)).
- **`push!` asks for the type of the key first,** with `key::T`. So a wrong key gives a `TypeError`, as in Julia, and changes nothing.
- **A program can not make a set from an array and an index,** because both structs have only an inner constructor without values.
- **A removed key leaves a gap,** whose hash is 0, and the index counts the keys and all new keys ([decision 224](#224-a-dictionary-holds-two-lists-and-the-index-of-the-sets-and-a-loop-ends-at-a-new-key)).
- **Rejected:** a table with a type parameter that holds the keys too. Each step of its search then has open types when only the run knows the type of the key. In [the probe](../../probe/identity-set.jl), a `push!` or an `in` needed 132 to 144 ns
  with it and 68 to 72 ns with the index, where stock Julia needed 30 to 36 ns.
- **Rejected:** a table with keys of the type `Any`. It takes a key of another type, and `==` of two sets gave a wrong answer.
- **Cost for a program without a set:** each function has the same machine code as before, but a call of `push!`, `in`, `length` or `==` with a value of an open type has one method more in its list. An executable with exact types only keeps its size,
  283,681 bytes in the measure. One with the four calls on open values takes the code of the set too, although it never makes a set: 303,841 bytes in place of 295,201. This holds for each own method of a function of the language, and not only for a set.
- **Shown by:** [SetLibraryTest.jl](../../test/SetLibraryTest.jl), against the `IdSet` of stock Julia.

## 219. A constant can hold a struct that can not change

**Built** in step 4 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md), and now a case of [decision 266](#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it) ([language.md](../package/compiler/language.md#constants)).
**The owner** approved it on 2026-12-25 with the design of the step. `const stderr = StandardStream(2)` is the first use: Julia names such a value by a constant, so a program that names it needs no change.

- **The first use makes the value,** as for each constant with a computed value. So the struct can have its own constructor, and it can hold a list.
- **No program sees a difference between two uses,** because `===` compares two structs that can not change by their fields.
- **Rejected: a call of the struct in the place of each use.** It stores nothing, but it holds only for structs of literals, and a large struct is made at each use. With the computed constants, it would be a second mechanism for the same text.
- **Rejected: a function without arguments,** as `stderr()`. Each program of Julia that names `stderr` would need a change.
- **Shown by:** [StructConstantTest.jl](../../test/StructConstantTest.jl), against stock Julia and in both servers.

## 220. A task waits for an open file, and the kernel gets the list at each wait

**Built** in step 4 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([Task.c](../../runtime/Task.c), [tasks.md](../package/runtime/tasks.md#the-line), [language.md](../package/compiler/language.md#a-wait-for-an-open-file)).
**The owner** approved the design of the step on 2026-12-25: one wait for the text of a program, a terminal, a socket, the end of a program and a change in a folder, because Linux gives an open file for each of them.
The approved design names `epoll`. The change to `ppoll` is a choice of the assistant at the build.

- **`call_system(:poll, file, events)` is the only new wait.** Everything else of the outside is code of the library on other names of `call_system`, and the run process knows no `Process`, no buffer and no command.
- **`ppoll` gets all files that a task waits for, each time.** So the list of the tasks is the only state. A copy of the process needs no new object, an end of a run leaves nothing behind, and a regular file as the standard input works.
- **Rejected: `epoll`.** It keeps the list in the kernel, so a wait with 10,000 files costs less. But this list is a second state: a copy of the process shares it with the first one, a file that a program closed leaves it only at
  times, and it refuses a regular file. A program can change to it later without a change of the language.
- **Rejected: a thread for each wait, or signals of the kernel (`SIGIO`).** The first one needs a lock at each change of the line, and the second one says only that something came.
- **Cost:** each wait takes time for each file in the list. Two tasks that send each other a byte through two pipes need 0.9 µs for each wait with its write and its read, beside 1 task that waits for another file. Beside 100
  such tasks it is 9.4 µs, and beside 1,000 it is 89 µs: three runs of each, on 2026-12-25, on a machine with other work.
- **In a test,** the wait and the other names of the outside need `declares(outside_effect)`, as a C function. A test has files of its own, but no environment and no program of its own.
- **Shown by:** [OutsideTest.jl](../../test/OutsideTest.jl).

## 223. A pair is a struct of the library, and the language only takes it apart

**Built** on 2026-12-25, as the open rest of part 3 of step 4 of [the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#loops-pairs-and-hash) ([pair.gl](../../library/library/pair.gl)). **The owner** approved with the plan that
`Pair{A,B}` is a struct and that `a => b` is a call of a function, and ordered the build on 2026-12-25. The points below are proposals of the assistant. [language.md](../package/compiler/language.md#pairs) has the rules for a program.

- **`=>` is one more sign without a meaning,** as `∘`, `|>` and `in` are ([decision 189](#189-two-signs-are-operators-without-a-meaning-in-the-language)). So its method, `==`, `isequal`, `hash`, `isless` and the print of a pair are ordinary code of the library.
- **The compiler and the run process know `Pair` for two things only:** `a, b = pair` with `for (a, b) in pairs`, and an array such as `[1 => 2]`, whose print does not show its type. Julia does both with `iterate` and `typeinfo_implicit`. An own `iterate` gives `Any` for both
  parts, because its result has one type for each step. So the code reads the two fields.
- **They know it by its name and its form:** a struct that can not change, with the name `Pair`, two type parameters, and two fields of these types. A program without the library can write this struct itself. A mutable `Dict` or `IdDict` with two type parameters has the
  same rule for the print of an array.
- **`DEPTH => 1` in a `with` and `:limit => true` in an `IOContext` are parts of the call,** with a kind of node of their own. So a scoped value and an output with keys need no library, and make no pair.
- **Rejected:** a type of the language, as a tuple is. Each function of the compiler with a rule for each kind of type would need one more, and a program could write no method for a pair.
- **Rejected:** a pair that is a tuple with two parts. `(1 => 2) == (1, 2)` is `false` in Julia, and the two print in different ways.
- **Shown by:** [PairTest.jl](../../test/PairTest.jl), against the pairs of stock Julia.

## 224. A dictionary holds two lists and the index of the sets, and a loop ends at a new key

**Built** on 2026-12-25, as part 4.2 of step 4 of [the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md#dictionaries) ([dictionary.gl](../../library/library/dictionary.gl), [set.gl](../../library/library/set.gl)). **The owner** decided the order of the
entries, that a loop can remove entries and ends with an exception after a new key, and that a struct with its own `==` needs its own `hash`, approved the design with the plan, and ordered the build on 2026-12-25. The other points are proposals of the assistant.
[library.md](../package/library/library.md#the-dictionaries) has the rules for a program.

- **`Dict{K,V}` and `IdDict{K,V}` are ordinary code of the library:** a list of the keys, a list of the values, and the `KeyIndex` of [decision 218](#218-a-set-holds-its-keys-and-an-index-without-a-type-parameter-holds-their-hashes). `Set` and `IdSet` have the first list and the index.
- **A remove makes a gap and moves nothing.** The hash of the key becomes 0, and its place in the table goes away with a shift of the places behind it. So the table never fills with marks of old keys. A gap at the end of the lists goes away at once.
- **A new key closes the gaps** when the table of the places is full. The hashes, the keys and the values then move in one call, and no method of the program runs. The table keeps its size when a quarter of the lists or more was gaps, and else it becomes two times as large.
- **The index counts all new keys,** and the state of a loop is the last place and this count. A step after a new key throws. The count and not the place decides, so the exception does not depend on the size of the dictionary.
- **A search ends before the first change,** and it reads the lists again after each `isequal`, because an own `isequal` can throw or change the same dictionary.
- **A comparison asks `===` first and then `isequal`,** as in Julia.
- **The methods take `D<:StoredDict{K,V}`,** so a call has one method for both kinds. They read the lists by number and not with a `for` over the dictionary, so the general code can run them.
- **A program can give the structs its own constructors,** such as `function Set(basket::Basket)`. A function can not have the name of a type of Julia, because in Julia such a function changes the type. But when the program has a struct with this name, as from the library, the
  function is a method of the struct. The reader sees one text and not the program, so the binder and the checker decide this. The server also stores and saves each constructor without `new` as a definition behind the struct.
- **Rejected:** a table that holds the entries, as in Julia. A remove in a loop then can show an entry two times, and the order changes at each growth.
- **`dictionary[key]` of a `Dict` has a method of its own,** which calls the hash and the search directly. The method for both kinds of dictionaries has one call more, and needed 1.23 times the time of Julia in place of 1.12.
- **A new dictionary from one of the same type is a copy of its lists and of its index,** as in Julia, so no key is hashed again. The gaps of the source are in the copy too. `Set{T}(set)` and `IdSet{T}(set)` do the same. Without these methods, a source whose type only the
  run knows gave each entry to the general code. `Dict{K,V}(table)` with 56 entries and `table::AbstractDict` then needed 40 µs in place of 0.6 µs, and 778,000 in place of 5,700 instructions, where stock Julia needs 0.6 µs. The measure `DictionaryCopies` keeps this.
- **`merge!` and `union!` read a source of the library by number,** and put in one key after the other. **Rejected:** a list of all entries before the first one. It needs memory, and 28 % more time when only the run knows the type of the source: 36 µs in place of 28 µs for
  a copy into a `Dict{Any,Any}`. `merge!(combine, dictionary, other)` and `setdiff!` keep the list, because `combine` can change the source, and a set can lose its own keys.
- **Limit: a removed key or value stays alive** until its gap closes, because an array has no way to empty one element. Julia has `Base._unsetindex!` for this.
- **Cost for a program without a dictionary:** a program with exact types only keeps its code. An executable leaves out each method that no value of the program can reach. So a program that calls `length`, `push!` or `==` with a value of an open type, or prints one, gets at most
  3,520 bytes more from the library, the dictionaries included. [The plan](../../plan/pending/the-program-gets-its-memory-back.md#the-size-of-a-program-that-makes-no-dictionary) has the table.
- **Shown by:** [DictionaryTest.jl](../../test/DictionaryTest.jl), 10,080 random series of edits, also in loops, against a model with the same order in stock Julia, with exact code and with general code, and [DictionaryUseTest.jl](../../test/DictionaryUseTest.jl), against the
  dictionaries of stock Julia.

## 225. A comparison of two branches is complete in the form that fits

**Built** on 2026-12-25 ([the plan](../../plan/done/a-comparison-of-two-branches-is-always-complete.md), [QueryAnswer.gl](../../server/QueryAnswer.gl), [QueryPart.gl](../../server/QueryPart.gl)).
**The owner** decided on 2026-12-23 that the size of the answer selects its form and that an option can name the form, and approved the plan with the three ways to select a part on 2026-12-25. The other points are proposals of
the assistant. [command-reference.md](../guide/command-reference.md#a-comparison-of-two-branches) has the forms.

- **The problem:** an answer has at most 10,000 characters of entries ([decision 133](#133-the-lists-of-an-answer-share-its-room)). The lines of a usual branch do not fit, so the answer had the first definitions and a number for the
  others. An agent did not learn which definitions changed.
- **Without an option, the answer has the most exact form that fits completely:** the lines, then the names in each group, then the number of changes in each group. An agent that gets names knows that no name is missing. The server finds the lines of one change
  after the other, and stops as soon as the changes that are left can not fit, also with their shortest entries.
- **`--names` and `--counts` name a form, and this form stays.** An agent that reads the answer with a program gets the form that it knows, and `left_out` says what is missing.
- **A part has one rule for each query:** `--in` and `--reached-by` select definitions of a program, and `uses`, `list` and `compare` take both. In a comparison, a change counts when one of the two programs has the thing in the part. So
  the answer has a definition that went away, and one that a function reaches only since the change.
- **`--reached-by` leaves out no definition that a run can need,** and it can have too many. The agent looks for the change that moved a result, so a missing definition is a wrong answer, and one too many is only a longer one.
- **An error in the part brings what no text names.** The checker stops at an error, so it does not know each call. A new method of `getindex` can block a test that has only `value[2]`, a new method of `==` can take away the
  hash of a struct, and a new struct with the field `size` can give `value.size` another type. So the part then has each own method of a function of the language, each struct with a field that the part reads from a value of an open
  type, and each scoped value. These are the inputs of the compiler that a new definition anywhere in the program changes.
- **Rejected:** only the own methods whose argument types are in the part. The checker looks at each method that a value of an open type can select, also at one for a type that the test never makes.
- **It uses the search of `merge --with-used`,** which follows each kind of definition, also constants and types. The search of the tests follows only the code that runs, so it knows no constant and no definition with an error.
- **The types of a call decide what a method with type parameters uses.** For `is_same(x::T, y::T) where {T}` with `x == y`, only the code for a call with two values of `Own` names the own `==` of `Own`. So what this code uses
  more than the method itself belongs to the caller, in a merge and in a part. The method without a caller comes with the code that a run selects, which can call each `==`: when a command names the method, when the method is a value,
  and when it is a method of a type.
- **Rejected:** the code that a run selects for each method with type parameters in the part. A test of `is_same(1, 1)` would then reach each own `==` of the program.
- **A type comes with all its methods.** Any code that gets a value can call it, and the checker does not always know where. The same rule holds for the names in a command.
- **Rejected:** lines for the first definitions and names for the others. Which definitions have lines would depend on the order of their names.
- **Rejected:** `--numbers` for the counts, because `show --numbers` prints the numbers of the things.
- **Rejected:** an option for the lines. It would give an answer without some of the changes, and `--all` or a part gives all lines.
- **Shown by:** [CompareTest.jl](../../test/CompareTest.jl) and [TypeParameterReachTest.jl](../../test/TypeParameterReachTest.jl); the comparison `servers`, where a plain model selects the changes of random names, groups and definitions, and gives each form; the comparison `reached`, where each function of a random
  program gives the same result in a program that has only the definitions that it reaches; and the comparison `reached-edits`, where the part of a test has each random edit that gives the test another result.

## 226. A search for callers computes the slots of an open call once

**Built** ([ShowAnswer.gl](../../server/ShowAnswer.gl)). **The owner** ordered it on 2026-12-25. An answer about the errors of a program names the functions that can not run. The search for them goes from each function with an
error to its callers, and asks for each call with values of open types whether it can call this function. The search keeps the slots that each such call can call.

- **Why:** the search asks for the same call again for each function that can not run, and each list compares the types of the call with those of each method. The measure is the first load of a converted editor
  with 11,873 definitions and 10,042 errors, one run on one core. It needed 644 G instructions, and 142 G with the kept slots and with the early end of the comparison of two methods
  ([decision 112](#112-a-call-that-can-stop-the-run-for-two-methods-without-a-winner-gets-a-warning)). The answers are the same byte for byte.
- **The slots of a call are the answer of a question in the memory,** `ASK_POSSIBLE_SLOTS`, so the next search has them too ([decision 254](#254-the-memory-of-a-program-keeps-the-functions-that-can-not-run)).
- **Rejected: a question with an answer in the store.** Each new method would then write the lists of all open calls of its function, and only a program with errors reads them.
- **Rejected: a comparison of the name of the function before the list.** It saves less, and it is wrong for a type in braces: a call of `Box{Int}` can select a method of `Box{T}`, whose slot has another name.
- **Shown by:** the tests of the functions that an error stops, in [OperationServerTest.jl](../../test/OperationServerTest.jl), [TypeParameterServerTest.jl](../../test/TypeParameterServerTest.jl) and
  [NewServerTest.jl](../../test/NewServerTest.jl), the comparison `proof`, and the row "a new method of a function with 300 methods that have an error" of [record.tsv](../../measure/record.tsv).

## 234. A method can take an abstract type of the arrays, and the language keeps its own arrays

**Built** on 2026-12-25 in step 4.2.1 of [the plan of the values](../../plan/pending/the-language-gets-the-values-of-julia.md#the-design-of-parts-42-and-43) ([Reader.gl](../../compiler/Reader.gl),
[LanguageMethod.gl](../../compiler/LanguageMethod.gl), [OpenOperation.h](../../runtime/OpenOperation.h)). **The owner** decided it on 2026-12-25: an own list type gets `length`, `iterate`, `==` and the other functions from methods of the library for
`AbstractVector{T}`. The other points are proposals of the assistant. [language.md](../package/compiler/language.md#the-own-methods-of-an-operation) has the rules for a program.

- **This is an addition to [decision 143](#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs).** A method of `length` can take an `AbstractVector{T}`, which also stands above each `Vector{T}`. The language computes `length([1, 2])` as before, also when only the run
  knows the type, so no edit changes what this call means.
- **Only seven functions have the addition:** `length`, `getindex`, `copy`, `iterate`, `==`, `isequal` and `hash`. The language computes each of them for each array, so the rule holds for every call. It has no `+` of two arrays, so a method of `+`
  for `AbstractVector{T}` would be refused at the call `[1] + [2]`, where Julia takes it.
- **`push!` and `setindex!` do not have it,** because an element can be a value of the program. `push!(shapes, circle)` asks the methods of the program, and a method for `AbstractVector{T}` would then win against the language.
- **An operation without a method ends the run,** where Julia computes it from the `size` and the `getindex` of an own array type. No `catch` takes this end.
- **The print `[4, 5]` of an own list belongs to the language** ([LanguagePrint.gl](../../compiler/LanguagePrint.gl)), and not to the library. A method `Base.show(io::IO, items::AbstractVector)` would also take the arrays of the language, and
  `show` does not have the addition. The print calls the own `length` and `getindex` of the list. A program without an own list gets no code for it.
- **Rejected:** a rule of the compiler for each function of an own array type. Each one needs code in the compiler, and an agent can not change it as a function of the library.
- **Shown by:** [AbstractArrayTest.jl](../../test/AbstractArrayTest.jl).

## 236. A whole number is a part of a type, first for the abstract types of the arrays

**Built** on 2026-12-25 for `AbstractArray{T,N}`, in step 4.2.1 of [the plan of the values](../../plan/pending/the-language-gets-the-values-of-julia.md#the-design-of-parts-42-and-43) ([Type.gl](../../compiler/Type.gl), [Description.gl](../../compiler/Description.gl),
[TypeMatch.h](../../runtime/TypeMatch.h)). **The owner** decided on 2026-12-25 that a whole number or a `Bool` is a type parameter, as in Julia. The general form for an own struct, such as `struct Grid{T,N}`, belongs to
[the type parameters](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4). The other points are proposals of the assistant. [language.md](../package/compiler/language.md#the-abstract-types-of-the-arrays) has the rules for a program.

- **`AbstractArray{Int,1}` and `AbstractVector{Int}` are one type with one text,** `AbstractVector{Int}`, as Julia prints it. The rules of the types see `AbstractArray` with two parts, and only the prints see the short name.
- **No description of an array lists the type above it.** The compiler and the run process find `AbstractVector{Int}` from the type of the elements. So a program without these types keeps its machine code and its descriptions.
- **In a description, a number is one word that is larger than each type number:** bit 62 is set, bits 60 and 61 hold the kind of the value, and the other bits the value. So the hash and the comparison of types need no other form.
- **Rejected:** `AbstractVector{T}` as a type of its own with one parameter. A matrix and a real `view` would then change the model of a type later.
- **Rejected:** two more types in the description of each `Vector{T}`. Each array type of each program then needs two more descriptions.
- **Shown by:** [AbstractArrayTest.jl](../../test/AbstractArrayTest.jl), and the comparison `type-parameters`, whose random types and methods have these types.

## 237. A range is a struct of the library, and a loop that only counts makes none

**Built** on 2026-12-25, in step 4.2.3 of [the plan of the values](../../plan/pending/the-language-gets-the-values-of-julia.md#the-design-of-parts-42-and-43) ([range.gl](../../library/library/range.gl), [Checker.gl](../../compiler/Checker.gl)). The points are
proposals of the assistant, which the owner approved with the steps of the plan. [library.md](../package/library/library.md#the-ranges) and [language.md](../package/compiler/language.md#the-signs-without-a-meaning) have the rules for a program.

- **The types and their order are those of Julia:** `UnitRange{T} <: AbstractUnitRange{T} <: OrdinalRange{T,T} <: AbstractRange{T} <: AbstractVector{T}`, `StepRange{T,S} <: OrdinalRange{T,S}`, and `OneTo{T} <: AbstractUnitRange{T}`. So a method for
  an `AbstractRange` or for an `AbstractVector` takes what it takes in Julia.
- **`first:last` is a call of a method of `:`,** with the rule of `x |> f` in [decision 189](#189-two-signs-are-operators-without-a-meaning-in-the-language). The language knows no type of a range.
- **A `for` over `first:last` with two values of the type `Int`, or over `eachindex` of an array, only counts.** The checker decides it from the types, and the loop keeps the code that it had without ranges. It calls no method of `:`, also when the
  program has one. For each other type of the ends, the loop calls `:` and then `iterate`.
- **A method of `eachindex` takes a type of the program or an `AbstractVector`,** so no loop over the places of an array gets another meaning.
- **`items[range]` is a method of `getindex` in the library.** The range is a type of the program for rule P1, so the language keeps the index with a number.
- **The items are of the type `Int` or `Char`.** Each other type is an error of the edit, so no range gives another result than Julia. The other whole numbers need `length` with another type, and the floats need the exact arithmetic of
  `StepRangeLen`.
- **Rejected:** a range as a type of the language. Each function for lists would then need one more case in the compiler and in the run process.
- **Shown by:** [RangeLibraryTest.jl](../../test/RangeLibraryTest.jl), which compares each function and each form with stock Julia.

## Open decisions

| Question | Used now |
| --- | --- |
| Who writes the result type of a function? | The compiler finds it. An agent can write it. |
| Must an accepted program still give the result of stock Julia when the editor runs in Giulia? | Yes, with the exceptions of [decision 1](#1-a-subset-of-julia-with-the-same-result) |
| Which name has the project in public? | `giulia`, which is close to the name of another tool for agents |
| How does an agent write that a C function is pure: with a command of its own, or with a text? | The constant `const LIBC_strlen_is_pure = true` ([decision 9](#9-a-library-is-a-definition)) |
| How does an agent say which program it read when it decides a merge conflict? | The decision is about the newest programs of the two branches |

## 149. A small merge says what it leaves out

**Built** in step 3 of [the plan of the small merge](../../plan/pending/a-merge-brings-single-definitions.md) ([MergeReport.gl](../../server/MergeReport.gl),
[program.md](../package/compiler/program.md#a-merge-of-single-definitions)). **The owner** approved the fields and the options with the plan on 2026-12-22. The answer
of `giulia merge … --only` names what a merged definition uses and the target does not have, and brings it only with `--with-used`.

- **Why the answer names it and does not bring it:** in the probe, one function used 393 others through its calls. An agent that wants one function must see this
  number before the program gets them.
- **How:** the source knows which method each call selects, so the answer names methods and not only functions. This holds for the version of the source. For another
  version of the definition, only the names in its text are known, and the answer names the function.
- **A method of a function of the language,** such as `length(Color)`, has no name in the text of its callers, and `a != b` calls the method of `==`. The answers of
  the compiler about the callers find such a method and its tests. A call in a closure counts for the method that has the closure, and `length` as a value counts as
  a use of each method of `length`, because only the run knows which one it calls.
- **When:** the server makes the fields before it takes the lock of the store, because they can need more time than the write. So no other agent waits for them. When
  another agent was faster, the server makes the merge and the fields again. A fault in the fields changes nothing ([decision 77](#77-each-request-has-a-process-of-its-own-which-writes-the-store)).
- **The tests** are found from the merged definitions to their callers. The other direction reads all tests of the source and all that they call, also when nobody
  calls the merged definition.
- **`--known` looks at the versions and not at the history:** it brings a definition when the source has a version that the start of the merge does not have. A `collect`
  makes the history shorter, so a choice by the history is another one after it.
- **The field `source_tests`** is not `tests`, because `tests` has the results in the answer of each merge.
- **Rejected:** `--replace` with `--known`. It would delete each change of the target in a definition that both have, without a name in the command.
- **Cost:** the time grows with the number of open edits of the source, and with the number of callers of the merged definitions.
  [The plan](../../plan/pending/a-merge-brings-single-definitions.md#11-what-step-3-built) has the times.
- **Shown by:** [SmallMergeTest.jl](../../test/SmallMergeTest.jl), and the random comparison `small-merges`, whose model gives the same fields.

## 215. `Type` is an abstract type above `DataType`, and as a value it is a `UnionAll`

**Built** on 2026-12-24, before part 4 of step 4 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md), because an exception of the cells of the editor has the field `cell_type::Type`
([Type.gl](../../compiler/Type.gl), [Description.gl](../../compiler/Description.gl), [FieldName.gl](../../compiler/FieldName.gl)). **The owner** ordered the field on 2026-12-24. The points below are proposals of the assistant.
[language.md](../package/compiler/language.md#a-type-as-a-value) has the rules for a program.

- **It stands above `DataType` as `AbstractChar` stands above `Char`.** So the selection of a method, `isa`, a union, a limit of a type parameter and the change of a value in a place need no rule of their own.
- **It is no other name for `DataType`.** Then `f(kind::Type)` and `f(kind::DataType)` would be one method, and Julia has two. And `Type{Int}`, which selects a method by the type, needs a type above it later.
- **A place of the type `Type` holds a box,** as each place of an open type does. The value in it is the address of the description, as in a place of the type `DataType`.
- **`Type` as a value has the type `UnionAll`,** as in Julia, and so have `AbstractVector` and `AbstractMatrix`. The value is the address of the description that `isa` and the selection have already, so the check of a value alone decides this.
  The description of `Type` has the kind of a union that names `DataType`, `UnionAll` and `Union`, with a mark that it is no union. The editor needs these values: a table gives a printer for each type of a value, with a row for `Type`, and a
  search for a place in a layout takes the type of the place, such as `AbstractVector`.
- **`AbstractVector` and `AbstractArray{<:Any,1}` are one type** in the language, so `===` gives `true` for them. Julia gives `false`, and `true` for `==`.
- **The functions that find fields take a value of the type `Type`,** because each such value is a type.
- **Rejected:** a place of the type `Type` that holds the address of the description without a box. Each function of the run process that reads an open value would need a second form for this one type.
- **Shown by:** [TypeFieldTest.jl](../../test/TypeFieldTest.jl), which compares each place and each use with stock Julia, and the comparison `prints`, whose random structs and arrays have places of this type.

## 227. A type in the text of a call has the type `Type{Label}`, and only a function with such a method selects by a type in the run

**Built** on 2026-12-25 in part 4 of step 4 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#the-steps-of-part-4) ([Selection.gl](../../compiler/Selection.gl),
[SelectionCode.gl](../../compiler/SelectionCode.gl), [TypeMatch.h](../../runtime/TypeMatch.h)). The points are proposals of the assistant. [language.md](../package/compiler/language.md#a-type-that-selects-a-method) has the rules
for a program.

- **Two types for one value.** `Label` in the call `f(Label)` has the type `Type{Label}` for the selection, and the type `DataType` in each place that holds it. For `NamedTuple` the second one is `UnionAll`
  ([decision 229](#229-namedtuple-as-a-value-has-the-type-unionall)). So `Type{Label}` needs no layout and no description, and a method `f(kind::DataType)` keeps its one code for all types.
- **A value of the type `DataType` leaves the selection to the run only when it must.** The same rule holds for `UnionAll` and `Type`. `DataType` is above `Type{Label}`, so the compiler can not select for `f(kind)` when `f` has a method with a `Type{…}`. The answer of
  `ASK_SELECTION` for `f(DataType)` says so with one more line. So the first such method of `f` checks its callers again and runs their tests again, and each later one does not.
- **The key of a value that is a type is the address of its description.** The code reads it from the value without a call and without a branch. Only the block of a function with a `Type{…}` asks for this key. Without this rule,
  each function that takes a `DataType` would make a row for each type. The block also has the numbers of `DataType` and `UnionAll`, so the run finds which of the two the type has as a value, and selects `f(::UnionAll)` for `NamedTuple`.
- **The `Tuple{…}` of a `hasmethod` and an `invoke` takes `Type{Label}`, `Type{<:Item}` and `Type{T}` too.** The question has the same key as a call with the type as its value. An `invoke` tests the value first, and its `TypeError` names
  `Type` without the braces, because the language has no value for `Type{Label}`. The editor copies a list with such an `invoke`, from the method of one cell type to the method of all cell types.
- **Rejected:** a type `Type{Label}` with a number and a description, as `Box{Int}` has. The run would make one for each type that reaches such a call, and a run whose program can change makes no type.
- **Rejected:** `Type{Label}` as the type of a variable, a field or an element. The editor has none, and each place would need the change from `Type{Label}` to `DataType`.
- **Shown by:** [TypeSelectionTest.jl](../../test/TypeSelectionTest.jl), which compares calls with a type in the text, with a `DataType` and with a value of the type `Any` with stock Julia, and random methods with `Type{…}` in the
  comparison `type-parameters`.

## 228. All values of `Val` have one type with 8 bytes, and these bytes are the key of the selection

**Built** in part 4 of step 4 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#the-steps-of-part-4) ([Val.gl](../../compiler/Val.gl),
[SelectionCode.gl](../../compiler/SelectionCode.gl), [TypeMatch.h](../../runtime/TypeMatch.h)). The points are proposals of the assistant. [language.md](../package/compiler/language.md#a-value-that-selects-a-method) has the rules
for a program.

- **One type for all values.** `Val(:dark)` has the type `Val{:dark}` for the selection, and the type `Val` in each place that holds it, as `Label` has the types `Type{Label}` and `DataType`
  ([decision 227](#227-a-type-in-the-text-of-a-call-has-the-type-typelabel-and-only-a-function-with-such-a-method-selects-by-a-type-in-the-run)). So `Val(name)` makes no type in the run.
- **The 8 bytes say what stands in the braces:** the mark of the key, 2 bits for a symbol, a whole number or a `Bool`, and 59 bits for the value. A symbol is there with its address, which stays the same until the process ends. So the key of
  a call is the value itself, and a call by a `Val` costs as much as one by a type.
- **`K` is a literal in an exact code.** A general code gets the 8 bytes from the selection, as it gets the types of its type parameters, and opens them into a value of the type `Any`.
- **The record of a test has the text of a symbol,** because its address is another one in the next process. A test that selects by a symbol with other characters than letters, digits, `_` and `!` runs at each request.
- **Rejected:** a type with a number and a description for each `Val{:dark}`, as Julia has. Most calls of `Val` in the editor have a symbol that only the run knows, and a run whose program can change makes no type.
- **Rejected:** a number that needs more than 59 bits, in a place of its own. The editor has no such number.
- **Cost for an executable:** the run process writes a `Val{:dark}` in the text of a `MethodError`, so each executable has the print of a symbol, also when its program has no `Val`: 8,192 more bytes with the code of the selection.
  The print in the language and the run process have the same small tables of the characters, 3,648 bytes. **Rejected:** a table with each range and each operator, which has 26,896 bytes.
- **Shown by:** [ValTest.jl](../../test/ValTest.jl), which compares each form with stock Julia, with a value in the text and with one that only the run knows. `compare_val_selections` does this for random
  methods and calls, also in the random comparison `type-parameters`.

## 229. `NamedTuple` as a value has the type `UnionAll`

**Built** on 2026-12-25 for the fault that [the plan of the operations](../../plan/pending/an-operation-is-a-call-of-a-function.md#9-questions-about-types) names
([BracesType.gl](../../compiler/BracesType.gl), [TypeQuestion.gl](../../compiler/TypeQuestion.gl), [TypeQuestion.h](../../runtime/TypeQuestion.h)). **The owner** ordered the type for the value `NamedTuple` on 2026-12-25. The points below are
proposals of the assistant. [language.md](../package/compiler/language.md#a-type-as-a-value) has the rules for a program.

- **The problem:** `NamedTuple isa DataType` was `true`, `DataType[NamedTuple]` was no error, and `pick(NamedTuple)` selected the method for a `DataType`. Julia has another answer for each.
- **`UnionAll` stands below `Type`, beside `DataType`.** So the selection of a method, `isa`, a union and a place of the type `Type` need no rule of their own.
- **A value has the same form as a `DataType`:** the address of the description. Only the number of the type before the value in a box is another one. So the print, the hash and the functions that take a type read both in one way.
- **One function says which of these types a type has,** `get_type_of_type` in the compiler, and `get_type_place` in the run process.
- **`Vector`, and a type of the program without its type parameters, are values of this type too.** Part 4 of step 4 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#the-steps-of-part-4)
  added them, because the editor has methods such as `get_kind(::Type{<:Cell}) = Cell`. Such a type has a description already, for `isa` and for the selection. The description also says now whether the type is a struct and
  whether its values can change.
- **A type with only its first types in braces is a value too,** such as `Pair{Int}` for a `Pair{S,T}`. **The owner** decided it on 2026-12-25, because the documents of the editor check their fields against
  such types, as in `check_field(document, :items, CellVector{Int})`. It has its description from `isa` and from the selection.
- **A type with a limit in its braces stays no value,** such as `Box{<:Item}`. For `struct Pair{S,T<:Item}`, Julia says that `Pair{Int} == Pair{Int,<:Item}` is `true` and `===` is `false`, and the language compares two addresses.
  `Row{Int}` for a `struct Row{S,T<:Vector{S}}` stays no value either: Julia gives its `T` a new limit, and prints `Row{Int64, T} where T<:Vector{Int64}`.
- **In a general code, `Pair{T}` and `Pair{T,<:Item}` are one type,** which the run makes. It has the name `Pair{Label}`, because only the first one is a value.
- **`supertype(Box)` has an answer only when the type above has all its types in braces, or none.** Julia compares two types without their type parameters by the names of these parameters, and the language does not keep them.
- **`fieldtype(T, name)` has the type `Type`** when only the run knows the type of the field. The run process makes the box with the right type. The field `expected` of a `TypeError` has the type `Type`, as in Julia.
- **The description of `Type` names each of these types,** as the one of a union names its members. A mark in it says that `Type` is no union, because `Type` is not below `Union{DataType,UnionAll}`.
- **A type parameter as a value keeps the type `DataType` in a general code.** The run ends before such a code can use a type parameter that stands for `NamedTuple`, so no value has a wrong type.
- **Rejected:** `NamedTuple` as no value. The editor has places of the type `NamedTuple`, and `fieldtype` of such a field must give it.
- **Shown by:** [TypeFieldTest.jl](../../test/TypeFieldTest.jl) and [OpenStructTest.jl](../../test/OpenStructTest.jl), which compare each use with stock Julia, and the random comparisons `prints` and `type-parameters`, whose programs have values of this type.

## 230. A request keeps its state of the store, and writes code and results beside it

**Built** in [Store.gl](../../server/Store.gl), [Code.gl](../../server/Code.gl), [TestRun.gl](../../server/TestRun.gl) and [Explanation.gl](../../server/Explanation.gl). **The owner** chose it on 2026-12-25 for the
repair of a fault that the adversarial tests found. **The form is a proposal.**

A request loads a program in parts, when the compiler asks for them. `collect` gives the programs that stay other lines, so the memory of a program can read only the states of the store before the `collect`. A request
that wrote its machine code in the middle of its work got the newest state with it. When a `collect` ended before, a field that the run finds by its name was gone, and a type had its long number as its name.
A `build` wrote such an executable and said that all is good. A test failed for this reason, and the store kept the result.

- **One open transaction holds the state.** SQLite gives each reader in its mode WAL the state of its first read, and others write meanwhile. `collect` waits for no request, and no request waits for `collect`.
- **A write beside the state has only what belongs to no program:** texts, slots, machine code and results. Their rows name texts and not programs, so they are right in each state.
- **The connection of the request writes while its state is the newest one.** An `UPDATE` that changes no row asks SQLite, which refuses it at once when another connection wrote or writes. A `SELECT` that has a row stays
  open over the `COMMIT`, so SQLite keeps the state, and the next transaction reads the same one with the rows of the request. No other write can come between.
- **Else a second connection writes, until the end of the request.** A connection of SQLite can not write in an older state, so one connection is not enough.
- **A number in the memory never names another row.** `collect` deletes no text and no slot. Only the start of a server with other computed tables deletes texts, no request runs then, and the number of a deleted text
  is never used again. So the rows of the second connection name what the request means.
- **After its first write, the second connection also reads these tables.** The request must see what it wrote, and the places of the blocks must fit the newest code file, because `collect` can write a new one.
- **A long request keeps its state as long as before.** The log of SQLite can not become smaller than the oldest state that a request reads. A test, `explain` and `evaluate` have a limit for their time, and a request whose
  program runs with `giulia run` ends its state before it waits.
- **A test reads the sources of the server.** A query of these tables on the first connection gives no error and does not see what the request wrote. So the test refuses it, and also a transaction that another file than
  `Store.gl` begins or ends.
- **A write of a program takes the newest state,** because it moves a branch. It asks in its transaction whether the memory can still read the store, as before.
- **Kept results go away one time.** The comment at the table `results` is a part of the number of the computed tables, so a store of an older version makes these tables again.
- **Rejected:** the request asks after each write of machine code whether a `collect` ended, and begins again. Each command needs the check at the right places, and one that is not there gives a wrong answer
  without a sign. A request that ran code with an effect can not begin again.
- **Rejected:** `collect` waits until no request runs. A program that runs and a test without an end hold it for ever.
- **Not here:** a `collect` that changes no row of a program that stays. Then the memory of a program can read each later state, and the checks of a write and of a copy can go. It is a change of `collect` and of the lines.
- **The pool of a connection has 120 places of 1,200 bytes for short allocations,** and not the 40 of SQLite, because all statements of a request share one connection. With 40 places, the report of a failed test in a
  program where a call reaches 10,000 functions needed 2.7 % more instructions than with two connections, and a build 1.7 % more. With 120, the report needs 0.9 % less and a build 1.7 % less than with two connections.
  400 places give no more. A larger page cache did not help: with 16 MB in place of 2 MB, the report still needed 2.2 % more. Measured on 2026-12-26.
- **What it costs:** 0.19 ms for a request that needs the second connection, to open it and prepare its statements, with a store of 112 MB. It was measured with the C library alone, on 2026-12-25.
- **Shown by:** [CollectBesideRunTest.jl](../../test/CollectBesideRunTest.jl), which stops a request before its write and directly after it, until a `collect` ended, and counts the connections of both ways.
  [keep-state-over-commit.py](../../probe/keep-state-over-commit.py) shows the first way with SQLite 3.37.2, 3.45.1, 3.46.1 and 3.54.1: about 80,000 writes at random times lost no state, and a try that SQLite refuses
  ends in 2.7 ms at most.

## 233. A call with a list is the call with its values

**Built** on 2026-12-25 for [step 3 of the plan of the values](../../plan/pending/the-language-gets-the-values-of-julia.md#how-part-5-is-built)
([Selection.gl](../../compiler/Selection.gl), [TypeMatch.gl](../../compiler/TypeMatch.gl), [ListCall.gl](../../compiler/ListCall.gl)). **The owner** approved the design of the two forms on 2026-12-22, and on 2026-12-25 the order of
the work. The points about the made slots and about the order of the methods are proposals. [language.md](../package/compiler/language.md#a-method-with-any-number-of-values-and-the-elements-of-a-list) has the rules for a program.

- **The body of `count_cells(title, cells::Cell...)` is compiled one time.** It gets the values as one tuple of the type `Tuple{Vararg{Cell}}`, so no number of values and no list of types makes a code of its own.
- **A call with a known number of values goes to a made slot,** `rest count_cells(String, Vararg{Cell,2})`. Its tree makes the tuple and calls the body. The selection, `hasmethod`, a keyword and a call of a value take it as they
  take the slot for a default value.
- **A call with a list goes to a made slot too,** `spread count_cells(Tuple{String,Vararg{Cell}}; width::Int)`. Its tree gets the tuple of all values and has the calls with the parts. When the compiler knows the count, there is one
  such call. Else the tree tests the count, and then the tuple with `isa` for each method with `...`. So a call with a list follows each rule of a call with values, and no rule stands two times.
- **A long list leaves nothing in the process.** `isa` of a tuple writes no row, so 10,000 lists with other types cost no memory. Only a list that is not longer than the fixed arguments of the methods selects as a
  call with values of open types does.
- **The order of two methods compares their whole signatures.** A method with `...` accepts fewer types than another one when it does so for each number of values. When neither does, the rule `tuple_morespecific` of Julia decides, as for
  `f(::Box...)` and `f(::Any)`. In the last place, a member of a union does not win against the union, so `f(::Union{Int,String}...)` wins against `f(::Any, ::String...)`. Where a type parameter or another rule for a union can decide, the call ends with
  the message for two methods. This order is not transitive, so the winner must win against each other method that fits.
- **A function with `...` as a value** has the entry `called f(Vararg{Any})` for each count that has no entry of its own. The run process gives it the address of the values, and it calls `spread f(Tuple)`.
- **An array with a list,** `Cell[cell, row...]`, uses the walk of `(cell, row...)` over the values in the run process (`collect_list`). It counts the elements, takes the memory one time, and puts each element there as the type of the
  array needs it.
- **A list that fits two methods where none wins ends the run,** and it is no error of the call. `draw(::Shape...)` and `draw(::String...)` share only the empty list, so an error would refuse each `draw(items...)`.
- **The made tree gives a value when each method that can fit gives one or never comes back, and one of them gives one.** So `value = make(text; names...)` is right when a method of another callable struct only throws, as for a
  call with values ([decision 131](#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none)). A call in such a tree that gives no value never comes back, so it is no error, and its code ends there: `take(items...)`
  as a statement is right when the method `take()` only throws.
  A default value can select another method: `pick()` of `pick(size = 5)` calls `pick(5)`. So a method with a default value counts as one that never comes back only when each method that this call can select never comes back.
- **An operator with a list whose count only the run knows is a loop.** `|(flags...)` is `(a | b) | c`, as Julia joins the values of `+`, `*`, `|`, `&` and `xor`. The made tree has one `|` for the first two values and one in a loop over the others, so
  each step selects its method for two values. A choice of the assistant.
- **`string`, `error`, `print` and `println` with such a list are a loop of prints.** `string` prints into an `IOBuffer`, and `error` takes the text of `string`. So each value has the text of a call with this value alone, and the four functions
  need no form with an open count in the machine code. A choice of the assistant.
- **Rejected:** a block and a selection in the run process for a list. It needs a second form of the rows, of the texts of errors and of the record of a test.
- **Rejected:** a code for each list of types, as Julia makes up to a limit. A call with lists of random types then compiles without an end.
- **Cost:** a call with a list whose count only the run knows makes a tuple of all values and one of the rest, and tests the count and the types. With three values it needs about 510 ns. The same call with written values needs 41 ns, and
  the call with the list needs 33 ns in Julia, which compiles a code for the types of the list. The number of the methods of the function changes little. The walk over the list for one tuple needs about 130 ns of this.
- **Shown by:** [ListArgumentTest.jl](../../test/ListArgumentTest.jl), [ListConstructorTest.jl](../../test/ListConstructorTest.jl) and [ListArrayTest.jl](../../test/ListArrayTest.jl), which compare each rule with stock
  Julia, [LanguageListTest.jl](../../test/LanguageListTest.jl) for the functions of the language, the random comparison `list-arguments`, and the random programs of the language. [ListCallServerTest.jl](../../test/ListCallServerTest.jl) has the edits, for both servers.

## 249. A list of keywords is one tuple with names, and the method opens it

**Built** on 2026-12-25 for [step 3 of the plan of the values](../../plan/pending/the-language-gets-the-values-of-julia.md#how-part-6-is-built)
([Keyword.gl](../../compiler/Keyword.gl), [ListCall.gl](../../compiler/ListCall.gl)). **The owner** approved the design of the two forms on 2026-12-22, and on 2026-12-25 the order of the work. The other points are proposals.
[language.md](../package/compiler/language.md#keywords-from-a-value) has the rules for a program.

- **All keywords of a call with a list are one tuple with names,** `(; size = 1, options..., color = 2)`. The run process makes it with the rule of Julia: a name keeps its first place, and the last value with it wins.
- **The call goes to the made slot of a call with a list** ([decision 233](#233-a-call-with-a-list-is-the-call-with-its-values)), so a list of values and a list of keywords can stand in one call.
- **When the compiler knows the names, the call is the call with these keywords.** Each rule and each error of a call with keywords holds without a second form.
- **With other names, the small code of the method opens the list.** It puts a mark in the place of each keyword of the method in front of the list, so each keyword has a known place there. A name that is not a keyword of the method makes the
  tuple longer, and the code throws a `MethodError`. So the names of the keywords stay in the method, and a new keyword compiles no caller.
- **An empty list is a call without keywords,** which can select a method that has none. The caller tests the length only when such a method can fit, or when a default value of a method that can fit can select one.
- **A list of values whose count only the run knows can have a method for one count that does not take the keywords.** This is no error of the call when a method for another count takes them. The made tree then gives this one method its keywords as
  a list, and the small code of the method throws as for a list whose names only the run knows.
- **`options` in a body can only go behind a `;`, and `length(options)` counts it.** In Julia it is a `Base.Pairs`, whose loop gives pairs. A tuple with names would give another result without a message, so each other use is an error.
- **Rejected:** a search for each keyword by its name in the small code. It needs one search for each keyword and one more for the names that the method does not have. The mark needs one walk for all of them.
- **Rejected:** a code for each list of names, as Julia makes. A call with lists of random names then compiles without an end.
- **Shown by:** [ListKeywordTest.jl](../../test/ListKeywordTest.jl), which compares each rule with stock Julia, the random comparison `keyword-lists`, and for the edits [ListCallServerTest.jl](../../test/ListCallServerTest.jl).

## 231. `String(value)` calls a method for each value that is no text and no bytes

**Built** on 2026-12-25 for the JSON window of the editor ([Reader.gl](../../compiler/Reader.gl), [Checker.gl](../../compiler/Checker.gl), [OpenOperation.h](../../runtime/OpenOperation.h),
[library/conversion.gl](../../library/library/conversion.gl)). **The owner** approved on 2026-12-25 that the values other than bytes call methods of the library. The points below are proposals of the assistant.
[language.md](../package/compiler/language.md#the-methods-of-string) has the rules for a program.

- **The problem:** the language had only `String(copy(bytes))`. The editor calls `String` with a symbol, with a text and with a list of characters, often with a value of an open type.
- **`String(text)` is a part of the language,** and gives the text itself with no call. The run already did this for a value of an open type, so both ways agree.
- **A method takes only a type whose values are no text and no bytes:** a symbol, a number, a character, and an array of them that is no `Vector{UInt8}`. So no method changes what the language does, and
  the compiler needs no rule for a method that competes with the language.
- **For an open type, the run looks at the value first.** A text is the result. Bytes give their text, and the array is empty after it ([decision 286](#286-stringbytes-empties-the-array-and-an-iobuffer-knows-the-place-of-its-next-byte)). For each other value it selects a method.
- **Rejected:** `String(name)` of a symbol in the language, as `Symbol(text)` is. The list of characters needs a method in each case, and the method for a symbol is one line with `string(name)`.
- **Rejected:** a method for each type, as `item in items` allows. Then a program could give `String(text)` another meaning.
- **Shown by:** [ConversionTest.jl](../../test/ConversionTest.jl), which compares each kind of value with stock Julia, with known and with open types.

## 232. `enumerate(items)` and `zip(items, others)` are forms of the `for` loop

**Built** on 2026-12-25 for the JSON window of the editor ([JoinedLoop.gl](../../compiler/JoinedLoop.gl)). **The owner** approved on 2026-12-25 that `enumerate` is a form of the loop. The points below are proposals of the assistant.
[language.md](../package/compiler/language.md#the-count-and-the-element-and-two-lists-together) has the rules for a program.

- **The problem:** the editor has 422 loops over `enumerate` or `zip`, and Giulia had none of the two. As code of the library with `iterate`, a pass costs 325 ns, and about 3 ns in stock Julia. A list with an open type was refused there.
- **The checker writes the loop as a plain one with a hidden count,** as [decision 205](#205-a-loop-over-a-value-of-the-program-calls-iterate-and-each-other-loop-stays-as-it-is) does with the calls of `iterate`. Each pass makes the tuple `(count, element)` from hidden variables, and LLVM takes it away. So each kind of loop
  gets the form: an array, a text, a tuple, a range, a value of an open type and a struct with `iterate`.
- **`zip` goes through its first list,** and reads each other list at the place of the count, after a test of its length. So the lists behind the first one are arrays and tuples. A text has no place for a count, and a struct needs a second
  walk with its own state.
- **The facts are those of the plain loop.** The test of the length stands right before the read, so the read of a `zip` throws no `BoundsError`.
- **Both names belong to the language now,** as `eachindex` does, and a program can not define them.
- **`enumerate(items)` and `zip(items, others)` at another place are values of the library,** as in Julia, for example in `map(f, enumerate(items))`. The structs `Enumerate` and `Zip` have type parameters and an `iterate` with a tuple in each pass. This is
  the slow way above, so the loop does not use them. A method for another type is an error of the edit, because the loop does not call it, and Julia does.
- **Rejected:** a rewrite in the reader. The reader knows no types, so it can not know that a struct needs `iterate`, and the text of a method would get another form.
- **Shown by:** [JoinedLoopTest.jl](../../test/JoinedLoopTest.jl), which compares each kind of list with stock Julia, with known and with open types.

## 240. `string(x; base, pad)` and `round(x; digits)` call functions that the language has as text

**Built** on 2026-12-25 for the JSON window of the editor ([LanguageText.gl](../../compiler/LanguageText.gl), [Checker.gl](../../compiler/Checker.gl)). The points below are proposals of the assistant.
[language.md](../package/compiler/language.md#a-number-with-a-base-and-a-count-of-digits) has the rules for a program.

- **The problem:** the editor writes numbers with a base, such as a color with `base = 16, pad = 2`, and rounds with `digits` at about 25 places, some of them on values of an open type. A function of the language took no keyword there.
- **The checker writes the call as a call of a function in `NUMBER_FUNCTIONS`,** as it does with `IOContext(io, key => value)`. One function takes a whole number with a sign, one takes one without, and one takes a value of an open type and
  tests its type. So the reader, the printer and the compiler of the machine code need no new form.
- **The functions do the steps of Julia.** `round` multiplies with a power of 10 and divides by it. Above the largest float, the power goes in two halves. For an odd count of digits, Julia computes the half with `log` and `exp`. The
  language has neither, and reads the nearest float from a text. The bits are the same for each count of digits.
- **A missing `base` or `pad` is the number of Julia in the call,** 10 or 1, because a function of the language has no default values.
- **Rejected:** a method with keywords in the library, such as `Base.round(x::Float64; digits::Int)`. A call `round(x)` with an open type selects by the values alone, so it would find this method. An own method of the language for a type of the
  language is refused for the same reason.
- **Rejected:** functions of the machine in C. They need a new instruction for each call, and the facts of the compiler do not read them.
- **Not here:** `sigdigits`, a rounding mode, and an open value in a program that has a method of `round` for it. The last one needs a selection with keywords between the methods of the program and the language.
- **Shown by:** [NumberKeywordTest.jl](../../test/NumberKeywordTest.jl), which compares each type of a number, each kind of base and about 700 counts of digits with stock Julia.

## 245. A union as a value has the type `Union`

**Built** in [BracesType.gl](../../compiler/BracesType.gl), [Checker.gl](../../compiler/Checker.gl) and [MadeType.h](../../runtime/MadeType.h). **The owner** decided on 2026-12-25 that the language gets a union as a value before `Val`.
**The form is a proposal.**

The constructor of a document of the editor checks each field against its declared type, which is often a union, as in `check_field(document, :selection, Union{Nothing,Reference})`. So such a type must be a value.

- **`Union` stands below `Type`, beside `DataType` and `UnionAll`.** `Union{Nothing,Int} isa Union` is `true`, and `pick(::Union)` wins against `pick(::Type{T}) where {T}`, as in Julia. `Union` itself is a `DataType`.
- **A value has the form of each type as a value:** the address of the description. A union had a description before, for `isa`, for a field and for the selection, so there is no new form in the memory.
- **A union has one form in the language,** so `===` compares two addresses: `Union{Int,Nothing} === Union{Nothing,Int}`.
- **The three types have one order,** `DataType`, `UnionAll` and `Union`: in the names of the compiler, in the description of `Type`, in the list of the types of the exceptions, and before the methods of a block that selects by a type.
- **`Union{Nothing,T}` has the type `Type` in a general code,** because it is `Nothing` when `T` is. The run process makes the union and the box. A type parameter `T` alone has the type `Type` there too, because it can stand for `Label`,
  for `Box` or for a union. So `make_cell(T, value)` selects its method by the type that `T` stands for.
- **A union with a member that is no value,** such as `Union{Nothing,Box{<:Item}}`, is refused as a value, as this member alone.
- **A union with a member below another one,** such as `Union{Label,Item}`, is refused as a value, and the text of the error gives the type to write. Julia leaves out the member and has the type `Item`.
  When such a union, or a tuple type with such a part, becomes a value in the run, or when it stands in the braces of a type that the run makes, the run ends. So no program gets a type that Julia does not have. The run also makes such unions
  for `isa`, for `<:` and for the type of a field. The member changes no answer there, so the run goes on.
- **`nameof` and `supertype` of a union** are an error of the edit, or end the run. In Julia, they throw a `MethodError`.
- **Not here:** the parts `type.a` and `type.b` of a union, and a union of two types that only the run knows. One method of the editor uses both. `uniontypes(type)` came with
  [decision 358](#358-the-low-bits-of-a-number-the-members-of-a-union-and-map-with-names-that-only-the-run-knows).
- **Rejected:** a union as a value with the type `DataType`. A method for a `DataType` would then take it, and Julia selects another one.
- **Shown by:** [UnionValueTest.jl](../../test/UnionValueTest.jl), which compares each use with stock Julia.

## 246. A command is a literal, and its meaning is a method of `cmd_gen`

**Built** in step 4 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([Command.gl](../../compiler/Command.gl), [language.md](../package/compiler/language.md#a-command)).
**The owner** approved the design of the step on 2026-12-25: `` `git log $name` `` gives a `Cmd`, no shell reads it, and the literal calls a function of the library, as a `for` calls `iterate`. The points below are choices of the assistant at the build.

- **The language knows only the words.** The checker makes the call `Base.cmd_gen((("git",), ("log",), (name,)))` from the literal, as Julia does. `Cmd` is a struct of the library, so the compiler has no type, no layout and no code for it.
- **The store keeps the literal,** with its quotes. So `giulia show` gives the text that the agent wrote, and the names in it are uses, as those in a text.
- **The parser refuses each command that Julia reads in another way than its text shows:** a byte that nobody sees, more than one `\` before a backtick, and a backtick in the code of a value. Julia reads the last one in two steps, and the first step ends
  the literal at this backtick.
- **A `|` between two commands and a `~` at the start of a word are errors** with the text to write in their place. Both are in Julia. The first one is a second way to write `pipeline`, and the second one is the only place where a command reads the environment.
- **`in` is the name of a field.** The input of a program is `process.in` in Julia. The word stays an operator at each other place.
- **Rejected: a type of the language for commands.** It would need a print, a layout and an equality in the compiler for one library.
- **Rejected: a text that the run splits into words.** The value of a variable could then end a word, which is the fault of a shell that a command does not have.
- **Shown by:** [CommandTest.jl](../../test/CommandTest.jl), with 3,000 random commands against `Base.shell_parse` of stock Julia, and the comparison `reader`.

## 247. A program that runs has a task of the library, which waits for its end

**Built** in step 4 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([process.gl](../../library/library/process.gl), [Command.c](../../runtime/Command.c), [library.md](../package/library/library.md#commands-and-programs)).
**The owner** approved the design of the step on 2026-12-25. The points below are choices of the assistant at the build.

- **The library calls the C library for programs and for the environment.** The owner approved this on 2026-12-27, before the land. The first form had this code in the run process, so each executable had it, also one that starts no program: a small
  one had 8,192 bytes more, and its start needed 9,700 instructions more. A function of the library is only in the executables that use it. This is the rule for the plain parts of the run process in section 5.4 of [the roadmap](../../plan/pending/the-roadmap.md).
- **`pidfd_open` gives an open file for the end of a program,** so the wait for it is [the wait for an open file](#220-a-task-waits-for-an-open-file-and-the-kernel-gets-the-list-at-each-wait). The task of the library starts with the program, asks for its end, and notes it.
  So the system keeps no program that ended, also when nobody waits.
- **`posix_spawn` starts a program,** because no code of the language can run between `fork` and `execve`. Its own search uses the `PATH` of this process, and it does not run a script without `#!`. So the library looks for the program itself, in the
  order and with the errors of `execvp`, which Julia uses.
- **A process of its own ends the programs of a test.** It is the subreaper of the test, so it finds each program, also one of another program and one with a session of its own, and also after a crash ([runtime.md](../package/runtime/runtime.md#the-programs-that-a-program-starts)).
  **Rejected:** a list of the programs in the process of the test, which nobody reads after a crash, and `PR_SET_PDEATHSIG` for each program, which `posix_spawn` can not set.
- **`SIGPIPE` is off from the first write into a pipe on.** A write into a pipe without a reader then gives an error, which the library makes an `IOError`. The output of the process itself keeps its end of today: `./program | head` stops.
- **In a run of the server, the output of a program comes through a pipe.** The run process reads it while it waits for a file or a time, and the library waits so for the end of each program. So the text of the program stands before the next print of the run.
- **Rejected: a file in memory for this output.** Nothing bounds its size while the program runs. The run process keeps only the first and the last part of an output.
- **Rejected: a signal for the end of a program (`SIGCHLD`).** It says only that some program ended, and a library of C in the same process can take it.
- **Cost:** a task for each program, with its stack of 4 MB in the addresses. Only the pages that it uses need memory.
- **Shown by:** [ProcessTest.jl](../../test/ProcessTest.jl), against stock Julia.

## 248. A merge without a conflict refuses a decision

**Built** in [MergeAnswer.gl](../../server/MergeAnswer.gl) and [Merge.jl](../../src/Merge.jl). **The owner** chose it on 2026-12-25. An agent sends a text, or the names of things that go away, to decide
the conflicts of a merge. Another agent can decide them first, with a merge in the other direction. Then one branch has all edits of the other one, and the merge has nothing to compare. `giulia merge`
refuses such a decision and changes nothing.

- **Why:** the server in the language made the merge and left the decision away without a word, so the agent believed that its text holds. The server in Julia did the same when the target had all edits. When the
  source had all edits, its text replaced what the other agent decided.
- **The answer names the branch that has all edits, and what the agent can do:** a merge without the decision, or an edit with `giulia set` or `giulia delete`. An edit names the program that the agent read, so it can not replace
  the work of another agent by accident.
- **Also for single definitions:** the merge refuses a decision when the target has all edits of the named definitions.
- **An empty text is no decision.** So a command with `-` and an empty input makes the merge.
- **Rejected:** the text as an edit after the merge. The agent gets its version, and nobody sees that it replaced the decision of another agent.
- **Not here:** a merge of two branches that both have edits of their own uses the whole text, also for a definition without a conflict. An agent needs this for a new definition that its decision calls.
- **Shown by:** [SmallMergeTest.jl](../../test/SmallMergeTest.jl), [MergeTest.jl](../../test/MergeTest.jl) and [ServerTest.jl](../../test/ServerTest.jl). The random comparison `servers` sends such decisions to both servers.

## 250. A closure has one code for each count of values that a call can give

**Built** in [Closure.gl](../../compiler/Closure.gl) and [ClosureCheck.gl](../../compiler/ClosureCheck.gl) by [five forms for the JSON editor](../../plan/done/five-forms-for-the-json-editor.md). **The owner** ordered
the work on 2026-12-25. **The form is a proposal.** The numbers from 231 to 249 belong to other branches.

`(a, b = 1) -> a + b` has two methods in Julia: one for two values, and one for one value, which computes `b` and calls the first one. A function with a name has a slot of its own for the second method.

- **The slot of a closure has the count of its values:** `Closure {1, f(Int)}(Any, Any)` and `Closure {1, f(Int)}(Any)`. So each part of the compiler that finds the line of a method for the code of a closure stays as it is.
- **The tree of the shorter code has the whole block.** An assignment of the default value to its argument stands before it, and the variable has the written type of the argument. So both codes have the same types and one type of
  the result.
- **The check of the method checks each default value one time,** with the arguments before it, and a default value must fit the type of its argument, as for a function with a name. So a shorter code has no error of its own.
- **The run finds the code by the count of the values.** The description of the type of the closure has an entry for each count, as that of a function with a name. An instance that holds the closure gets the default value of now.
- **Two forms are refused.** `(a, b = b) -> b` means the variable `b` around the closure in Julia, and a reader takes it for the argument. A closure in a default value would stand in more than one code, and no method of
  the JSON editor has one.
- **Rejected:** a slot such as `default Closure {1, f(Int)}(Any)`, as for a function with a name. Each use of the slot of a closure then has two cases.
- **Cost:** a block with `n` default values is compiled up to `n + 1` times, once for each count that the program calls or that a value of an open type can get.
- **Shown by:** [DefaultClosureTest.jl](../../test/DefaultClosureTest.jl) beside stock Julia, and [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl) for the updates.

## 251. The run tests a name, a type and an element of an open type

**Built** in [FieldName.gl](../../compiler/FieldName.gl), [TypeQuestion.gl](../../compiler/TypeQuestion.gl) and [MadeType.gl](../../compiler/MadeType.gl) by [five forms for the JSON editor](../../plan/done/five-forms-for-the-json-editor.md).
**The owner** ordered the work on 2026-12-25. **The form is a proposal.**

- **`getfield(value, name)` with an open `name`** finds the field by its name for a symbol and by its number for an `Int`, and `S <: T` tests that each open side is a type. Each other value throws the `TypeError` of Julia,
  which a `catch` can take. The checker refuses only a type of which no value can fit, such as `Union{Nothing,Label}` for a name.
- **`value isa T` with a variable, a field, an index or a call as `T`** asks the run whether the type holds the value, with the test that the general code of a method has. Each other form of `T` is a type of the text. The test tells the
  checker nothing about the type of the variable on the left side.
- **`[value]` with an open `value`** makes an array in the run whose type comes from its values, in the way that the general code of a method already had. For the compiler, the array is a `Vector`.
- **The code of `[value]` names the open type of its array,** `Vector` or `Vector{<:Item}`. So the builder of an executable knows that the program can make each array type below it, and the file
  has the methods that take one.
- **Values of two types** give the array the type of Julia ([decision 285](#285-the-array-and-the-variable-whose-values-have-two-types)).
- **The limits of a general code hold here too:** an instance makes no type that no text of its program names
  ([decision 188](#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows)). No `catch` takes this end, because Julia gives a value there.
- **`getproperty`, `setfield!`, `isdefined` and the other functions of a field keep the error,** because no program needs an open name there yet. The message says to test the name with `isa`.
- **Cost:** nothing for a program without these forms. Each form was an error of the checker.
- **Shown by:** [FieldNumberTest.jl](../../test/FieldNumberTest.jl), [TypeQuestionTest.jl](../../test/TypeQuestionTest.jl) and [OpenArrayTest.jl](../../test/OpenArrayTest.jl) beside stock Julia, and [ExecutableSlotsTest.jl](../../test/ExecutableSlotsTest.jl).

## 252. A use of the type `Any` takes a part of a tuple with names

**Built** in `read_field`, `take_called_field` and `take_property` of [Machine.c](../../runtime/Machine.c) by part 1 of section 20 of the plan
[a-field-is-found-by-its-name.md](../../plan/pending/a-field-is-found-by-its-name.md#20-the-design-of-a-part-of-a-tuple-with-names). **The owner** approved this part on 2026-12-25.

```julia
find_entry(layout, key) = get(layout.by_key, key, nothing)
find_entry((spans = [], by_key = entries), key)
```

- **The run gives the part with the name,** as a value of an open type, when the value is a tuple with names. `read_field` and `take_property` look for a field first, so `layout.size` of a struct costs what it did.
- **Each read whose value can be a tuple with names takes a part,** because it has the type `Any` ([decision 336](#336-a-read-of-a-field-gives-any-when-a-tuple-can-be-the-value)).
- **`getproperty(value, name)` and `getfield(value, name)` do the same.** `hasproperty` and `propertynames` ask the names of the tuple, and `keys(value)` of the library is `propertynames(value)`.
- **A name that the tuple does not have ends the run without a `catch`,** as in [decision 164](#164-a-tuple-with-names-has-the-type-of-julia), because the run can not make the type for the `FieldError` of Julia yet.
- **The facts say that such a read can make a value:** a part gets a box. A field of a type that needs no box gets none.
- **`uses` and `rename` do not change.** A part has no number, so a new name of a field reaches no tuple, and the use stays in `open_uses`.
- **A name that no struct has** gets a warning ([decision 340](#340-a-field-that-no-struct-has-gets-a-warning-when-a-tuple-can-have-it)).
- **Shown by:** [OpenPartTest.jl](../../test/OpenPartTest.jl) beside stock Julia, [FieldNameServerTest.jl](../../test/FieldNameServerTest.jl) in the store, in an instance and in an executable, and
  [ExecutableSlotsTest.jl](../../test/ExecutableSlotsTest.jl).

## 253. Each type asks one time whether an own method for properties can take it

**Built** ([OwnProperty.gl](../../compiler/OwnProperty.gl)). **The owner** ordered it on 2026-12-25. When only the run knows the struct of `item`, the checker of `item.size` asks whether an own `getproperty` can take a value of the
type of `item`. The answer is a question of the compiler with the name `getproperty(Item)`, `ASK_TAKES_PROPERTY`. `setproperty!`, `hasproperty` and `propertynames` have the same question.

- **Why:** the answer compares the type with each own method, and each use asked again. A half of the text of a converted editor asks it 12,617 times about 317 types. With the end of the text for the type
  parameters below, the first `set` of a quarter of this text, 4.4 MB with 5,703 errors, needs 681 G instructions in place of 978 G, and that of a half needs 2,946 G in place of 4,337 G: 370 s in place of 588 s on one core of a
  loaded machine. One run each, on 3bea26ccc, and the answers are the same byte for byte.
- **An edit checks less:** before, each function with such a use read the list of all own `getproperty`, so a new one checked all of them again. Now it asks again only about the types, and a use is checked again only when the
  answer for its type changes. In a program with 1,000 open uses and 100 own `getproperty`, a new one that can take none of their values needs 0.29 G instructions in place of 13.79 G, and 39 ms in place of 1,098 ms.
- **Rejected: a table of the answers beside the questions.** A function then has no read of the own methods. After an edit that adds one, it keeps its old check. The random edits below find this fault: in a
  trial without this read, 115 of 120 edits gave another answer than a new program.
- **The type parameters of a struct come from the end of the text of its tree** ([BracesType.gl](../../compiler/BracesType.gl)). Each comparison of two types can ask for them, and the reader of the tree read all fields before
  them. **Rejected: nodes that the compiler keeps for each struct.** The condition of a struct puts other types into these nodes, so each caller needs its own.
- **Cost:** one more kind of question, so the table with a place for each name and kind is 2 % larger, and one row in the store for each type of an open use.
- **Shown by:** [OwnPropertyTest.jl](../../test/OwnPropertyTest.jl), which counts the checked functions after an edit, [TypeParameterTest.jl](../../test/TypeParameterTest.jl), the random edits of the comparison `properties`, and the
  row "a new own `getproperty` beside 1000 open uses that it can not take" of [record.tsv](../../measure/record.tsv).

## 254. The memory of a program keeps the functions that can not run

**Built** ([ShowAnswer.gl](../../server/ShowAnswer.gl)). **The owner** ordered the repair of the slow small edit on 2026-12-26. The three parts are proposals of the assistant. An answer names the functions that can not run, so each
edit and each `test` looks for the callers of each function with an error, and for their callers. In the program of the first key press of the editor, 3.0 MB with 186 errors, this search was nearly the whole time of a small edit.

| The program of the first key press, 8 cores, one run, 34d4f2231 against 89418a8e5 | Before | Now |
| --- | --- | --- |
| 186 errors, which stop 3,000 functions: `set` of one method | 10.3 s | 0.24 s |
| 186 errors: `test` with no change | 5.0 s | 0.04 s |
| one error in a function that most functions call, which stops 2,586 functions: `set` of another method | 9.9 to 11.4 s | 0.26 to 0.89 s |
| the same: `test` with no change | 4.7 s | 0.02 to 0.07 s |
| the same: the `set` that brings this error for the first time | 16.7 s | 10.2 s |
| 186 errors: the first `test` after a new start of the holder | 4.5 s | 2.9 s |
| no error: `set` of one method, `test` with no change | 0.16 to 0.40 s, 0.12 s | 0.19 to 0.46 s, 0.13 s |

- **Each answer about a body is read once.** The search asked for each function that can not run who calls it, and read the same answers again: 708,000 reads of 4,391 different answers. Now it writes down which slots an answer names when it
  reads the answer for the first time.
- **`ASK_POSSIBLE_SLOTS` is a question with an answer in the memory only:** the slots that a call with values of open types can call. An edit that changes the methods of `measure` makes the answers of the calls of `measure` old, and only
  the next search computes them again. So an edit of a program without an error does no work for it. The store does not keep these answers ([decision 226](#226-a-search-for-callers-computes-the-slots-of-an-open-call-once)), so the first
  search after a new start of a holder computes them all.
- **The uses of a property for all names share one list of methods** (a proposal of the assistant). The types of `item.size` select the methods of `getproperty` that can fit it, and the name `size` does not. So the answer for
  `getproperty(Item, Symbol) where {.size}` has the codes for this name, and then the lines of the answer for `getproperty(Item, Symbol)`. When a method comes or goes, the answers of all names become old together with the shared one.
  For the whole text of the JSON editor and an edit that changes two structs, 505 uses of a property have 110 different types. Before, these uses needed 1.5 s of the 1.6 s for all 5,710 open calls. With the shared list, this edit goes from
  5.2 s to 4.0 s, in two runs with 4 processors.
- **Shown by, for the shared list:** the comparison `properties`, which asks for each open use of a property after each random edit and in a new program. When the shared answer gives no news to the answers of the names, it finds old
  answers. The list by the code before, beside the new one, is the same in 3,405 comparisons with random programs and in 1,554 of the whole text.
- **The memory of a program keeps the result of its last search.** An edit and its tests need the same functions, and so does the next request. The search reads only the faults, the answers of questions and their inputs. So the result
  is old when `change_count` of the program grew: a question got an answer or another input, or an answer that waited for a check holds. A new name of a function is an input too, and it can change which error counts first.
- **Rejected: the search goes one time over all functions of the program,** with a list of the callers of each one. It needs no reads twice, but it reads the answers of all functions, also for one error that stops nothing: 2.8 s for the
  tests of the program above in place of 0.2 s.
- **Rejected: an edit changes the kept result.** An edit can repair one error of two, or add a method that a call can select now. A function that stays blocked then has another error in its answer, so the change needs the same search.
- **Shown by:** the random comparison `obstacles`, whose branch gives the answers of a new branch with the same text after each edit, merge and new start of the server. When the kept result does not become old, each of its rounds finds a
  difference. The old and the new search, beside each other in one server, gave the same functions in each of 23,972 searches of the comparisons
  `obstacles`, `histories`, `servers`, `store`, `program-merges`, `small-merges`, `conditions` and `field-renames`, and both servers of the table gave the same answers byte for byte.
  [HolderTest.jl](../../test/HolderTest.jl) has one edit of each kind, and the rows "an edit beside an error that stops 2000 functions" and "the tests with no change and an error that stops 2000 functions" of
  [record.tsv](../../measure/record.tsv) hold the cost.

## 255. A power with a float as the exponent is a method of the library

**Built** ([Reader.gl](../../compiler/Reader.gl), `needs_method_for`, and [power.gl](../../library/library/power.gl)). `x ^ 2.4` calls a method of `^`, as `String(symbol)` and `write(path, text)` call methods of the library
([decision 204](#204-the-functions-for-arrays-are-code-of-the-library-and-two-forms-of-the-language)). The language computes a power only with a whole number as the exponent, so a method for two numbers with a float as the second one changes
no meaning. A method of `^` for each other pair of numbers is still refused.

- **Why:** the window of the editor computes the lightness of a colour with `((c + 0.055) / 1.055) ^ 2.4`. The result needs the bits of Julia, which come from two tables of 2 KB and from the logarithm and the exponential function around them.
- **Rejected: a function of the run process,** as for a whole exponent. Each executable carries the small run process, so each one gets the tables, also when it has no such power.
- **Rejected: `pow` of the C library.** Its last bit differs from that of Julia for some powers, and another version of the library can give another one.
- **Each `muladd` of Julia is an `fma`.** The other copies from Julia have a multiplication and then an addition in its place, because Julia does not join them there. In the power of two floats it does. Of 40,000,000 random powers, 51 differ
  between the two forms, and Julia 1.14 and Julia 1.12.7 have the joined form in all 51. With the setting `-C generic`, for a processor without this operation, Julia 1.12.7 has the other form in all 6 of 4,000,000. The library has one result on each processor.
- **Shown by:** [PowerTest.jl](../../test/PowerTest.jl), and the comparison `numbers`, which has the four pairs of types with known and with open types.

## 256. The check of a body finds a missing answer inside itself

**Built** ([Question.gl](../../compiler/Question.gl)). **A proposal, which adds to [decision 27](#27-a-question-that-waits-stops-and-a-loop-continues) and does not replace it.** The check of a body and the search
for a result type start the loop for a missing answer inside the computation, and then continue with the answer. At most 16 of these loops run inside each other (`INSIDE_LIMIT`). Behind that depth, and in a
circle, the computation stops, and the loop around it finds the answer as before.

- **Why:** a body started again from its first line for each missing answer. In the first `set` of a converted editor with 5,515 definitions, 37,600 computations stopped, one body started 77 times, and the questions spent
  8.9 of their 25 s on computations that stopped. With this, the `set` needs 707 G instructions in place of 824 G, and the part of the bodies and functions 12.9 s in place of 19.6 s on one processor. One run each on 34d4f2231, with
  a clock in the server. With 8 processors, this change alone saves 7 of 42 s. Together with the look at the names of [decision 112](#112-a-call-that-can-stop-the-run-for-two-methods-without-a-winner-gets-a-warning), the
  `set` needs 28 s and 583 G instructions, the mean of two runs.
- **The same answers and records:** in both forms a computation waits for its first missing answer. So the questions come in the same order, and the same circles come out. In the store of this `set`, each question has the
  same answer, and the same reads in the same order. Only 215 questions that no kept answer reads are gone: computations that stopped later had asked them.
- **The stack:** the check of this text uses 172 kB of the stack of 8 MB, and 164 kB without a loop inside a computation. The worst case is a chain of functions whose calls stand deep in an expression. With
  400 levels in each function, 16 loops use 1.35 MB, so 0.42 kB for each level. Another walk of the compiler needs 2 kB for each level already in one function. So, by calculation, one function fills the
  stack at about 4,000 levels, as before, and eight functions in a row at about 2,400 levels in each one.
- **Circles:** all questions of a circle must stand in one list. A loop inside a computation that meets an open question of an outer loop ends, and hands its open questions to the loop around it. So the loop that has this
  question gets the whole circle in one list, the same one as without loops inside of computations. A program with circles needs the same work as before: from 11.7 % less to 0.3 % more instructions in 15 programs with 100 to
  1,500 functions.
- **Rejected: a loop that gives up its questions.** The next loop then walks over the same chain again, and so do up to 16 loops. A ring of 300 functions without written result types needed two times as many instructions. The language
  refuses such a ring, but an agent waits for the error.
- **Only these two kinds:** they have 91 % of the time of the computations that stop. The facts ask for many answers together with `ask_each`, and the loop chooses their order, so nothing changes for them.
- **Rejected: a deeper limit.** With 32 loops, the check of the same text needs 0.4 s less, and the stack that a chain of calls can use doubles.
- **Rejected: the callees before the callers,** in an order from the names in the texts. Most of the lost time, 5.6 s, waited for the result type of a call whose types only the check of the body knows.
- **An exception** in a computation ends the process of the server, as before, and the next process reads the store. So no question stays open. This follows from the code. No test makes such an exception.
- **Shown by:** the tests "behind a chain of each length" in [CheckerTest.gl](../../test/CheckerTest.gl), where random circles start at each depth up to the limit and behind it, the chain of 10,000 functions in
  [CheckerTest.jl](../../test/CheckerTest.jl), the random comparisons `questions`, `servers` and `store`, and the row "a ring of 300 functions without written result types" of [record.tsv](../../measure/record.tsv).

## 257. The memory of a check has no replaced texts and no spare room

**Built** ([Question.gl](../../compiler/Question.gl), [ProgramStore.gl](../../server/ProgramStore.gl)). **The owner** approved the four changes on 2026-12-26. What each question of a check keeps in memory gets smaller:

- **The questions about one name are a list.** Before, a table had a place for each name and each of the 52 kinds, and most places were empty.
- **The first record of a question has a list with room for one record.** An array that grows takes room for 8 elements at first, and most questions get one record.
- **The reads of a record have exactly their room.** An array that grows has up to two times the room of its elements.
- **The old texts of the inputs go away** when they have 16 MB together. A text of an input is replaced when a request adds many methods to one function: each method gives the function a new list of its methods. In the
  whole editor, 186 MB of such lists stayed until the end of the `set`.

- **Why:** the first `set` of the whole editor stopped. A run has 4 GB of memory, and an array of more than 16 KB needs pages in a row and never moves. The `set` wanted 129 pages in a row. 24,844 pages were free, but the longest row had 90.
- **What it gives,** measured on 2026-12-26 with a clock for the live values. `main` is 21791fbb0. The runs had a limit of 8 GB or less for the memory of all processes, so no run had the late searches of
  [decision 187](#187-a-request-of-the-server-searches-for-free-memory-late). At the same place of the check, with the same number of questions:

| | `main` | With the four changes |
|---|---|---|
| the whole editor, 36,022 definitions: live after 678,900 questions | 1,916 MB | 1,294 MB |
| the whole editor: the first `set`, 4 processors | stops after 377 s | ends after 509 s |
| the whole editor: the largest memory of a process | 4,084 MB at the stop | 3,779 MB |
| the key press, 5,527 definitions: live after 168,700 questions | 362 MB | 284 MB |
| the key press: the largest live memory of a process | 445 MB | 352 MB |
| the key press: the largest memory of all processes together, 8 processors | 1,846 MB | 1,565 MB |
| the key press: the first `set`, 8 processors | 30.7 s, 589.5 G instructions | 31.6 s, 587.7 G instructions |

- **The same answers.** The key press gives the same bytes. No number and no text of the store depends on the changes.
- **A larger limit was rejected here, and on 2026-12-27 the owner decided to raise it** for the processes of the server, from 4 to 8 GB ([decision 267](#267-a-process-of-the-server-has-8-gb-of-memory)). With the four changes, the
  whole editor still needed 3.8 of the 4 GB, and a smaller program without errors stopped. The reason against it stays true: the live memory grows with the program, so the next larger program can stop again.
- **Rejected: a table of the kinds that a name can have.** It is smaller too, but each new kind of question needs a rule there. In the program of the key press, 63 % of the names have one question and 99 % have fewer than ten, so the walk over the list is short.
- **Rejected: to drop the old texts after each request.** The walk looks at each question, and a small edit replaces a few texts.
- **Shown by:** "a request that gives one function many methods drops the old lists of them, and its program has all methods" in [HolderTest.jl](../../test/HolderTest.jl), and the random comparisons `store`, `servers`, `questions` and `proof`
  with a limit of 0 bytes, so that each update drops the old texts.

## 258. The compile processes take their work from one list

**Built** ([Code.gl](../../server/Code.gl)) by step 4 of [the plan of the check on all processors](../../plan/pending/the-check-of-a-program-uses-all-processors.md). **The owner** approved the shared list with the longest text first on 2026-12-26.

- **Why:** before, each process had a fixed share of the functions, such as each eighth one. The time of a function in LLVM differs from 0.7 ms to 2.3 s, so with 8 processes the first one ended after 6.2 s and the last one after 9.9 s.
- **The list is the order of the lengths of the texts.** The process of the request makes it before the copies, so each copy has it. The copies share one file in memory without bytes, and its place is the count of the functions that they took. No two copies get the same function, because the system moves the place in one step.
- **The system does this only for a file that a process opened by a path.** Such a file has a lock for its place, and a file of `memfd_create` has none: in a test on Linux 7.0, 8 processes took up to 68,186 of 400,000 places two times. So `make_shared_file` in [System.gl](../../server/System.gl) opens the file in memory again, by its path in `/proc/self/fd`. Then no place was taken two times. Without `/proc`, the request ends with an error that names the path.
- **The result does not depend on the copies.** The blocks go into the code file in the order of the request. When some functions have a fault, the answer names the first one in this order, and how many more there are. So one processor and many give the same bytes.
- **A copy that ends early loses at most one function.** The others take the rest of the list. A new copy starts only when functions are left.
- **What it gives,** measured on 2026-12-26 with the first `set` of the program for one key press: 5,527 definitions, 21,207 functions for LLVM, 131 tests. One run each, with a limit of 7 GB for 8 processors
  and of 6 GB for the others, so without the late searches:

| Processors | Fixed shares | One list |
|---|---|---|
| 16 | 25.8 s, 587.5 G instructions | 23.5 s, 593.0 G instructions |
| 8 | 31.6 s, 587.7 G instructions | 27.8 s, 593.2 G instructions |
| 8, both ways in one server | 29.5 and 30.0 s | 27.4 s |
| 4 | 35.6 s, 588.1 G instructions | 33.0 s, 588.3 G instructions |
| 1 | – | 65.7 s, 587.0 G instructions |

- **The work is divided evenly,** measured on 2026-12-27. With 32 processes, the longest share of the time of the processor is 1.08 to 1.17 times the mean for the `build` of the compiler, and 1.13 and 1.24 times for this `set`. With 16 processes, it is at most 1.04 times the mean.
- **The memory is the price.** With 8 processors, the largest memory of all processes together is 1,780 MB in place of 1,565 MB. With 16, it is 1,877 MB in place of 1,674 MB. A process grows until its end, and the longest texts make it grow most. With the list, each process starts
  with such a text, and all of them end at the same moment. Then they have 525 MB of their own together, and with the fixed shares 318 MB at the largest moment.
- **The bytes are equal.** The code file is the same with 1, 4, 8 and 16 processors, and in one server it is the same with the fixed shares and with the list. With planted faults, the answer is the same with 1 and with 4 processors.
- **Rejected: the place of the next function in memory that the copies share.** The language has no atomic values.
- **Rejected: a message from the process of the request for each function.** It waits for the copies one after the other today, and would need a loop over the events of all of them.
- **Shown by:** "the machine code and the fault of a request do not depend on the count of the compile processes" in [NewServerTest.jl](../../test/NewServerTest.jl), and
  "processes that move the place of a shared file never get the same place" in [LanguageTest.jl](../../test/LanguageTest.jl).

## 259. The fields with a fixed size stand first in a struct that can change

**Built** ([Layout.gl](../../compiler/Layout.gl)). **Approved by the owner on 2026-12-26 at 09:13** ("yes, build both changes on a branch with the new sentence"). In a struct that can change, the fields whose size does not depend on a type parameter
stand first in memory, in the order of the text. So a code for `cell::Cell` reads and writes them at a constant place, and asks the run process for no field.

- **Why:** without the fixed places, a draw of the converted JSON editor asks for the place of a field 202,624 times. 104,418 of these look ups are for the fields of a `ReactiveCell`, whose first field is `value::T`. The fixed places take
  away 110,732 look ups, and the draw needs 7.1 ms in place of 8.3 ms.
- **The order of the text stays the order for the program:** `fieldnames`, `getfield` by a number, the print, and the order in which `new` takes its values. Only a program that reads the memory itself could see the difference, and the
  address of a struct that can change is no pointer for C.
- **A struct that can not change keeps the order of the text in memory,** because C reads such a struct as Julia lays it out.
- **The price is memory for some structs:** `(a::T, b::Int8, c::Int)` needs 24 bytes in place of 16 when `T` is `Int8`. An edit of the struct also compiles each function again that reads a field at a constant place, as for a struct without type parameters.
- **One rule in one place:** the layout has the list of the fields that stand last, and the server and the run process get the order from it.
- **Rejected: another order in the text of the program,** with `value` as the last field. The converter then changes the order of `new` and of `fieldnames`, and each other program has the same cost.
- **Rejected: all fields in the order of their sizes,** to save memory. The fields before the first `T` would then get other places too, and nothing asks for it.
- **Shown by:** [FieldPlaceTest.jl](../../test/FieldPlaceTest.jl), where open codes read and write the fields of random structs and stock Julia gives the same texts, the random structs of [TypeParameterTest.jl](../../test/TypeParameterTest.jl), whose
  descriptions are the same in the compiler and in the run process, and the tests of an update, of the old values and of `explain`.

## 260. An own method for properties stands under the name of its first type

**Built** ([OwnProperty.gl](../../compiler/OwnProperty.gl)). **The owner** approved the work on 2026-12-26. The points below are proposals of the assistant. A converted editor has an own `getproperty` and an own `setproperty!` for almost each struct with
cells. The layout of a struct says whether such a method takes its values, so the compiler compared each struct with each method. Now the input `ASK_PROPERTY_METHODS` has the methods of the four functions for properties by the name of
their first type, as `ASK_SUBTYPES` has the types by the name of the type above them. The layout of `Circle` compares only the methods under `Circle`, under each type above it, and under `Any`.

- **The list says which methods to compare, and `is_subtype` still decides.** Under `Box` stand the methods for `Box`, for `Box{Int}` and for `Box{T}`. The layout of `Box{Bool}` compares them all.
- **A method stands under a name only when nothing but this name matters.** `Any` has each other method: that for a union, that for a type parameter which two arguments share, and each one whose slot names a second type of the program or a type that the checker refuses.
  A refused type counts for each call, also when the first type does not fit. Each search reads the list for `Any`.
- **A name for a type stands under itself.** The slot of a method for `Cell` does not say that `const Cell = Box{Any}`, and the constant can come later. So a search also reads the list of each name for a type.
- **A type with another type below it compares all methods, as before.** A method for `Circle` can take a value of `Shape`. A walk down through all types below `Shape` reads more questions than there are methods when `Shape` is wide.
  A program can also have an error, such as a struct below a struct, so the search asks `ASK_SUBTYPES` and not whether the type is abstract.
- **The order stays that of `ASK_METHODS`,** because the search sorts the texts of the methods that it found, as `set_definition!` does.
- **The selection of a method keeps a read of `ASK_METHODS`,** although it does not look at its text. The search for the callers of a method goes through the readers of this question. In a trial without this read, 71 of 2,937 blocked functions were missing in an answer.
- **A union asks for each member,** so `Union{Nothing,Circle}` uses the answers of `Nothing` and `Circle`.
- **Rejected: a question that reads the list of all methods and gives the methods for one name.** Each new method starts each such question again, and each one reads the complete list.
- **Rejected: the same lists for each function.** Only these four functions have a method for almost each struct, and each list costs a question for each type in the store.
- **What it gives,** one run of each state, with the clocks of the questions. The whole editor as one text, on 1 processor with a limit of 8 GB and a load of 6 to 12: the layouts, the answers of `ASK_TAKES_PROPERTY` and the
  selections of property methods need 3.5 s in place of 96 s, all questions of the first check 66 s in place of 172 s, and the complete `set` 204 s in place of 454 s. The answer has the same 7.9 MB. The key press program, on 4 processors with a limit of 7 GB
  and a load of 6 to 9: the same questions need 0.12 s in place of 1.1 s, and an edit that adds a struct with an own method 2.0 s in place of 3.3 s. An edit that changes no own method, such as those
  of `selection` and `cell` in this program, needs the same time as before. The counts of instructions do not depend on the load: the first `set` of this program needs 545 G in place of 563 G, and the edit with the new struct 14 to 16 G in place of 30 to 33 G.
- **Cost:** one row in the store for each type with such a method, and one for each struct that asks. A program without such methods has two more rows, for `getproperty(Any)` and `setproperty!(Any)`.
- **Shown by:** the random edits of the comparison `properties`, which compare the found methods with all methods after each edit, and "a new own method starts only the layouts that it can change" in [OwnPropertyTest.jl](../../test/OwnPropertyTest.jl).

## 261. The facts of a cycle of calls do not depend on the names of its methods

**Built** ([Cycle.gl](../../compiler/Cycle.gl), [Summary.gl](../../compiler/Summary.gl)). **The owner** approved the build on 2026-12-26. The compiler lists the methods of a cycle of calls in the order of their names. A function can have
any name, so the facts of a method and the reasons of the facts must not depend on this order. `ASK_CYCLE_FACTS` now solves a cycle in three parts:

1. **The objects:** what each value can be and hold, and what each method changes and keeps. Called methods come first, and a method is solved again only when a summary that it reads changed. Each step only adds something, so the end is the same for
   each order. A solution gives its objects out in the order of the steps. When a called method later needs an object of its own, the solution starts again with this object at its place.
2. **The values of the facts and their reasons,** when all objects are complete. The work goes in rounds, and a round reads only the summaries of the round before. So the reason of a fact is the first step of the method that has one in the
   earliest round, and the way from a method to its last reason never comes back to the method.
3. **The promises,** which are the values that rest on a declaration.

- **Why:** a solution has room for 63 objects, and the later steps share the last one. Before, the objects came in the order in which the summaries of the called methods arrived, which was the order of the names. So a method with more than 63 objects
  could get another fact under another name. This program shows it with 32 lines `item = Holder([…])` in `first_part`. The names `a` and `b` for the two methods, and then `b` and `a`, gave "keeps nothing" the values yes and no:

```julia
mutable struct Holder
    values::Vector{Int}
end
function first_part(values::Vector{Int}, count::Int)::Holder
    start = second_part(count)
    start.values = values
    item_1 = Holder([1])                     # and 31 more of them
    return item_1
end
function second_part(count::Int)::Holder
    if count == 0
        return Holder([0])
    end
    return first_part([1], count - 1)
end
```

- **What changes in the compiler as a program,** with 3,596 functions, of which 1,244 are one cycle. Four functions have another value in five facts. Each of the four has more than 63 objects. When values share an object, the compiler
  counts too much and never too little: a yes is right, and a no can be too careful. Three facts are more careful now, and the two of `make_rest_tree` are less careful. No fact of another function changes, and the `set` gives the same answer.

| Function | Fact | Before | Now |
|---|---|---|---|
| `compute_layout(Program, Int)` | keeps nothing | yes | no |
| `make_rest_tree(Program, Int)` | keeps nothing | no | yes |
| `make_rest_tree(Program, Int)` | fresh result | no | unknown |
| `write_object_id!(LlvmWriter, String, Int)` | fresh result | yes | no |
| `write_open_operation!(LlvmWriter, Int, Bool, String, Int, Bool)` | keeps nothing | yes | no |

- **What it gives,** measured on 2026-12-26 against 655f5f9b4. Both servers ran at the same time and got the same edits in turn. The compiler as a program has ten tests of its own here. The first `set` of the key press ran with 8 processors:

| | Before | Now |
|---|---|---|
| 11 edits of the compiler as a program that solve the large cycle again: the mean of the `set` | 2.69 s, 63.7 G instructions | 1.19 s, 21.9 G instructions |
| the first `set` of the compiler as a program | 300.0 G instructions, 952 MB; 15.5 and 17.1 s | 258.1 G instructions, 967 MB; 14.0 and 14.8 s |
| the first `set` of the program for one key press | 29.7 s, 589.2 G instructions, 1,772 MB | 27.9 s, 588.7 G instructions, 1,787 MB |
| 11 small edits of this program | 0.30 to 0.38 s, 3.1 to 3.3 G instructions | the same |

- **A `set` and a build of the compiler without tests gain nothing,** because only tests ask for these facts.
- **The key press gains nothing,** because its largest cycle of calls has 6 methods. The difference of its first `set` in seconds is noise, because the instructions are equal.
- **Rejected: more objects.** A bit of a number stands for each object. More objects need a second number in each value, and a method with still more steps has the same fault.
- **Rejected: the names of the methods in another order,** such as the order of the text. The order of the text changes when a function moves to another place, and then the facts change too.
- **Shown by:** "methods with many values have the same facts under other names" and "the reason of a fact stays the same under other names" in [QuestionTest.gl](../../test/QuestionTest.gl), and the random comparison `questions`, which gives the
  functions of its programs other names. With the solver from before, both tests fail, and 5 of 60 random programs have another summary under other names.

## 262. A tuple whose names only the run knows has the open type `NamedTuple`

**The owner** answered on 2026-12-26 that the language gets the form as Julia has it. The points below are proposals of the assistant. `NamedTuple{(name,)}((value,))` makes a tuple with a name that is a value. In Julia, each list of names gives a new type in the run. Here the compiler gives each such tuple the type `NamedTuple`, and the run makes no type.

```julia
function constrain_field(name::Symbol, value)
    if value === nothing
        return NamedTuple()
    end
    return NamedTuple{(name,)}((value,))
end
```

- **The form is the one of `(steps..., step)`.** An open tuple with names has the symbol of its names as its first part, such as `width,height`. So the reader turns `NamedTuple{names}(values)` into `(names, values...)` with a mark, and
  each part of the compiler treats it as this form. The names come before the values, as in Julia.
- **The run process has one more function,** `name_values`. It checks the names, joins them into one symbol, and lets the code of `(steps..., step)` make the tuple. A second tuple with the same names finds the same symbol.
- **What it costs,** measured on 2026-12-26 in a loop with 300,000 passes, as the best of four runs:

| The tuple | Giulia | Stock Julia |
|---|---:|---:|
| one name and one value | 120 ns | 45 ns |
| 2 names, with the values in an array | 130 ns | 147 ns |
| 2 of the 3 parts of another tuple | 141 ns | 330 ns |
| 30 names, with the values in an array | 1,158 ns | 911 ns |
| `merge` of 3 parts with one name | 286 ns | 90 ns |
| 1,000 different names, for each one: the first time, and later | 140 ns, 135 ns | 784 ns, 54 ns |

- **The types of the parts are lost for the compiler,** so `options.width` has the type `Any`. The editor uses the form for options and for themes, whose code reads the parts by a name.
- **Rejected: a type for each list of names,** as in Julia. A type of the run needs a description, and the code that knows the type must be compiled in the run. No use in the editor needs this type.
- **Rejected: the exact type when the text has the names,** as in `NamedTuple{(:a, :b)}(values)`. `(a = 1, b = 2)` is the form for that, and with two results the type would change when a name of the text becomes a variable.
- **The limit of a type parameter decides before the types in a tuple.** `merge` of the library has a method with `first::D, other::D` for two dictionaries. A tuple is below no dictionary, so the method does not fit, and the call takes the method for tuples without a look at the types
  in the two tuples.
- **Shown by:** [ComputedNamesTest.jl](../../test/ComputedNamesTest.jl), with about 1,500 calls that give what stock Julia gives, and the random comparison `keyword-lists`.

## 263. A line of the text names the types for which a method has a code of its own

**The owner** decided on 2026-12-26, in [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#22-the-exact-codes-the-design-for-the-owner): the types come from lines in the text and not from the tests,
the line is `precompile(…)` as in Julia, and a line that does nothing is an error. A list with an open type is an error too, also where Julia takes it. The other points are choices of the assistant.

```julia
mutable struct Cell{T}
    value::T
end
function peek(cell::Cell{T}) where {T}
    return cell.value
end
precompile(peek, (Cell{Any},))
```

- **The line says for which types a method is worth a code.** No text of a caller names these types, because only the run knows them. A call then takes this code
  ([decision 268](#268-a-call-that-selects-its-method-in-the-run-takes-the-exact-code-of-a-line)).
- **The same text gives the same program.** **Rejected: the types that came in the tests.** Then each test must run before a build, and a test does not run the codes that the program has.
- **The line is a method of a function `precompile` of the language,** as [`maintains(List)`](#175-a-run-at-level-2-checks-the-condition-of-a-struct-where-a-method-ends-or-calls) is one of `maintains`. Its arguments are the function and each type of
  the list, so its name is `precompile(peek, Cell{Any})`. The store, the merge, the load and the history need no new form, and two branches can add lines for one function without a conflict.
  **Rejected: a part of the line of the function,** as `keeps(area, Algorithm)` is one. Then two branches that add a list have a conflict. A list can also name a type that the text defines after the function, and Julia stops
  at such a line. **Rejected: a new kind of definition.** 167 lines of the compiler and the server ask for the kind of a method, and each one needs a second look then.
- **The answer about the line has no code.** It names the function and the types, so an edit that takes one of them away gives the line an error, and a new name changes the line.
- **Each type is one that a value has itself,** and not `Any`, an abstract type, a union or `Cell`. The method can have such an argument, as `value` in `put(cell::Cell{T}, value)`. The line needs a type for it too, and
  two lines that differ only there mean one code. Julia gives `false` without a message for a list that leaves more than one type open. **Rejected: the rule of Julia,** which first cuts the list with the types
  of the method, so `(Cell{Int}, Any)` is right for `swap(cell::Cell{T}, value::T)`. Then two different lines can mean one code, and a line does not say which code it asks for. The error names the type to
  write when only one fits, here `Int`.
- **A line for a method without type parameters is right,** although it changes nothing: such a method has its code before the run. An edit that takes the type parameter of a method away then gives no error in another place.
- **`typeof(name)` in a list is the type of a function,** as in Julia. **The owner** agreed to this form on 2026-12-27. Its name is that of a function that is a value, so `typeof(string)` is an error here and right in Julia.
  It is the form of [decision 269](#269-typeoff-is-the-type-of-a-function-at-each-place-of-a-type). A command names the line as a person reads it: `precompile(apply, typeof(increase), Cell{Int})`. **Rejected: `Function` in the list.**
  Julia compiles a method for it only when the method does not call the function, and says nothing in the other case. The error for `Function` names the form with `typeof`. The type of a closure has no text.
- **Shown by:** the tests with `precompile` in [ReaderTest.gl](../../test/ReaderTest.gl), [PrinterTest.gl](../../test/PrinterTest.gl) and [CheckerTest.gl](../../test/CheckerTest.gl), "the types for which a method has a code of its own" in
  [BinderTest.jl](../../test/BinderTest.jl), [MergeTest.jl](../../test/MergeTest.jl) and [LoadTest.jl](../../test/LoadTest.jl), "each right line `precompile` compiles a method in stock Julia" in [CheckerTest.jl](../../test/CheckerTest.jl), which
  compares 4,042 lines, "a line `precompile` that names a function" in [BinderTest.jl](../../test/BinderTest.jl), and the random comparison of the readers in [LanguageComparison.jl](../../test/LanguageComparison.jl).

## 264. A call without a meaning in the language asks for a method

**Built** ([OpenOperation.gl](../../compiler/OpenOperation.gl), [Reader.gl](../../compiler/Reader.gl), [Checker.gl](../../compiler/Checker.gl), [OpenOperation.h](../../runtime/OpenOperation.h),
[order.gl](../../library/library/order.gl)). **That there is one rule and no list of cases: the owner, 2026-12-26. The other points: a proposal.** `isless((1, "a"), (1, "b"))`, `values[[1, 3]]` and `eachindex((1, 2))` compute nothing in the
language, so they call a method of the library. A method for values of the language is refused only when it takes a call that the language computes ([the rules](../package/compiler/language.md#the-own-methods-of-an-operation)).

- **One function has the knowledge.** `has_language_meaning` says for a function and the types of its values whether the language computes the call. The checker asks it before it looks for a method, the reader asks it for each method of a function of the
  language, and the run process has the same answers in its tables. A test compares the three for 23 types and each function.
- **This replaces the older rules for single forms:** the method of `String` for a symbol, and the power with a float as the exponent ([decision 255](#255-a-power-with-a-float-as-the-exponent-is-a-method-of-the-library)). An
  `AbstractVector{T}` still counts as a type of the program for the functions of [decision 234](#234-a-method-can-take-an-abstract-type-of-the-arrays-and-the-language-keeps-its-own-arrays), which the language computes for each array.
- **Each program can write such a method,** and not only the library. Julia has no difference between them either. Two methods for the same types are an error that names both, where Julia takes the last one.
- **A new meaning belongs into the library.** When the language gets a body for such a call later, it must refuse the methods that programs have for it.
- **`isless` and `<` of two tuples are two methods,** as in Julia: for `(1.0,)` and `(NaN,)`, only `isless` is `true`. `sort` and the others now call `isless`, and the function `comes_before` of the library is gone.
- **Rejected: a list of cases in the compiler,** one for `isless`, one for the index with a list and one for `eachindex`. It is the smaller change, and each later form, such as `[1] + [2]`, then needs the compiler again.
- **Rejected: a body in the compiler for each form,** as `==` of two tuples has. Each function then needs code in the compiler for texts, lists and tuples.
- **Cost:** an open `items[place]` with a whole number needs 406 instructions, and 405 before. An open `a < b` of two numbers needs 6 fewer. A sort of 10,000 tuples needs 2,891 million instructions, and 5,911 million with `comes_before`.
- **Shown by:** [LanguageMeaningTest.jl](../../test/LanguageMeaningTest.jl), [OrderFunctionTest.jl](../../test/OrderFunctionTest.jl), and "an edit of a method for values of the language runs only the tests whose calls it takes" in
  [OperationServerTest.jl](../../test/OperationServerTest.jl).

## 265. The help of the command line is a text in the program `giulia`

**Built** ([Help.txt](../../runtime/Help.txt), [Help.c](../../runtime/Help.c), [Usage.gl](../../server/Usage.gl)). **That the program has a help on the command line: the owner,
2026-12-26. The way: a proposal.** `giulia help`, `giulia help <command>` and `giulia <command> --help` print a page of one text file, which `compile.sh` puts into the program
([the help](../package/runtime/runtime.md#the-help)).

- **Why in the program:** a person asks for the help first in a new clone, where no store exists. Before, only a server had the help, so `giulia --help` gave
  `no server has this store open`, and `giulia start --help` made a store in a folder with the name `--help`.
- **Why one text:** the server in the language and the server in Julia had a copy each. Now the first one calls `find_help_page` in the program that it runs in, and the second one reads the file.
- **A wrong command gives the page of this command,** and not the text of all commands, which had 108 lines. An agent reads only what it needs for its next try. `giulia help --all` prints all pages.
- **Rejected: the help from a table that gives each command its function.** [Decision 87](#87-the-tools-are-a-program-of-their-own) names this table. It would be a part of the server, so it needs a store.
- **Rejected: the text outside of `runtime/`,** so that a change of the help keeps the version of the run process. Then a build of the program could have an old help under the same version, and
  `build_runtime` would keep it.
- **Cost:** 20 KB in `giulia`, and 24 bytes in an executable, for the name of the C file. A change of the help changes the version of the run process, as each change in `runtime/` does, so a store runs its tests again.

## 266. A program computes the value of a constant at its first use, and nothing can change it

**Built** by step 2 of [the-language-takes-more-code-of-julia-as-it-is.md](../../plan/pending/the-language-takes-more-code-of-julia-as-it-is.md#4-constants). **The owner** decided on 2026-12-26 that a process
computes a constant at its first use, and that a write into its value ends the run. The owner also approved the proposals of the plan for the rest.

```julia
const WHITE = make_color(255, 255, 255)
const NAMES::Vector{String} = String[]
```

- **The compiler makes a method `value WHITE()` from the definition,** as `first DEPTH()` for a [scoped value](#159-a-scoped-value-has-its-first-value-in-a-method-and-the-run-takes-back-what-a-with-set). So the
  record of a test, the kept result, the edit of a live program and the report of a fault need no new form. The type of the constant is the result type of this method.
- **Rejected: at the start of each process.** Each test is a process of its own and pays for all constants then. One exception stops each start, and an open call hides a part of the order.
  **Rejected: in the server after the edit.** An edit then runs code of the program, and the store holds values with addresses. **Rejected: at each use.** This was 37 % of a draw of the editor.
- **The order of the definitions has no meaning,** because the first use starts the computation, and it has no effect that a program can see. So the method declares `!outside_effect` and `same_result`. A no
  of the compiler is an error of the edit, and an unknown is a check of the run at the safety level 2. **Rejected: refuse an unknown too.** For 42 of 70 constants of the editor the compiler can not say it.
- **A write ends the run, and no `catch` takes it.** Stock Julia changes the value, and the result of a test then depends on what ran before it. A program that runs to its end gives the result of Julia.
  **Rejected: refuse a constant whose value has an array or a struct that can change.** 20 of the 73 constants of the editor are such values.
- **The processor finds the write:** the value lies in read-only memory, so no code tests anything, also not the code of C. **Rejected: a bit in each value,** which each write must read.
- **A write of the language that names the constant is an error of the edit,** such as `push!(NAMES, "a")`. A write in a method, such as `append!` or an own `setindex!`, is found in the run,
  because only the method decides if it writes into the constant.
- **The value is a copy,** because the memory of a run moves its values and gives free pages back. Nothing else holds the value at this moment, so a program can not see the copy.
- **The error of a constant is that of its method,** and a circle of constants names each of them. The constant that has the cause has the error, and not each constant that reads it.
- **An update of an instance forgets a value when its computation can reach changed code.** The plan said: when a function that ran changed. The server knows what the computation can reach, and the instance then
  keeps no list. An `update` can so forget a value whose next computation gives an equal value. The program sees only a new object.
- **A constant with a literal** and without a written type has no method: its value stands in the code of each use, as before.
- **Limit: a constant is no second name of a function,** as `const RUN = walk`. A closure is a value of a constant, as `const RUN = () -> walk()`.
- **Shown by:** [ComputedConstantTest.jl](../../test/ComputedConstantTest.jl), which compares the values with stock Julia, and [ComputedConstantServerTest.jl](../../test/ComputedConstantServerTest.jl).

## 267. A process of the server has 8 GB of memory

**Built** ([Server.c](../../runtime/Server.c), [Machine.c](../../runtime/Machine.c)). **The owner** decided the limit on 2026-12-27, and with it changed [decision 257](#257-the-memory-of-a-check-has-no-replaced-texts-and-no-spare-room).
**The way: a proposal.** Each process of the server, such as that of a request, of a holder or of a part of a check, can use 8 GB in place of 4 GB. A test, an instance and the program of `giulia run` keep 4 GB.

- **Why:** the platform of the editor with its tests has 28,223 definitions and no error. Each request of it used up to 4.2 GB, and one request for the values of all constants stopped at the limit. A request needs about two times its live memory,
  because the next search starts after as many bytes as live.
- **What it gives,** measured on 2026-12-27 with that platform and 6 cores. Each round changes 19,189 functions in one `set`, and both rounds go to one server:

| | Limit 4 GB | Limit 8 GB |
|---|---|---|
| the first round | 453 s. The check ends, and the tests stop at the limit. | 442 s, 1,244 tests ran |
| the largest process of it | 4,173 MB | 5,123 MB |
| the second round | stops at the limit after 15 s, without an answer | 339 s, 1,244 tests ran |
| the largest process of it | 4,155 MB | 5,737 MB |
| a `set` that stays below 4 GB: processor time, largest process | 429.1 s, 3,222 MB | 429.9 s, 3,222 MB |

- **It gives time, and no solution.** The live memory grows with the program, so the next larger program can stop again. A smaller memory of the check stays the work of
  [the plan of the check on all processors](../../plan/pending/the-check-of-a-program-uses-all-processors.md).
- **A program keeps its limit,** because the limit is a part of what a test gives: a test that stops with 4 GB must stop on each machine.
- **Above 4 GB, a run looks at the free memory of the system.** It reads the number before it takes new memory there, and again after each 256 MB. When less than 512 MB would be left, it searches, and then it stops with a message that has both
  numbers. Without this, the system ends the process on a small machine or in a small job, and the answer has no reason. In a job of 6 GB, the `set` of a text with 184 MB stops after 5.5 s with this message, and the server answers the next request.
- **This helps against one process that grows, and not against many.** A process below 4 GB does not look. In a job of 6 GB, the processes of one `set` of that platform reached the limit together, with 4.0 GB in the largest one. The system then
  ended the process of the tests, and the answer had `the process of the tests ended with the signal 9` in the place of their results.
- **The memory of files counts as free in a control group too,** when the system can take it back (`inactive_file` and `active_file` of `memory.stat`). The store writes files, and their pages count for a group until its limit. Without
  this rule, a request in a job would stop while the job has enough memory.
- **This changes the late search of [decision 187](#187-a-request-of-the-server-searches-for-free-memory-late) in a job,** because it reads the same number. A search waits only when 8 GB are free, so nothing changes in a job with a smaller
  limit. In a larger job whose files fill a part of its memory, a search can now wait where it started at once before. The first `set` of the program for one key press in a job of 10 GB shows no difference: 488.5 G instructions and 2,278 MB for all
  processes, against 489.2 and 490.2 G with 2,266 and 2,403 MB before.
- **The late search keeps its 1 GB.** It was a quarter of the region, and it would have become 2 GB.
- **Rejected: a look below 4 GB.** It can stop a request that would end, because another process can give its memory back in the next moment.
- **Rejected: a region as large as the memory of the machine,** as in an executable. A request that runs away then takes all memory of the machine before it stops.
- **Cost:** a request that runs away takes 8 GB before it stops, and a process reserves 12.2 GB of addresses in place of 6.1 GB.
- **Shown by:** "a run that watches the free memory stops when the system has less than the reserve, and it says how much is left" in [HolderTest.jl](../../test/HolderTest.jl).

## 241. A short form has the tree of the long one, and a note keeps it

**Built** in step 1 of [the plan of the simple forms](../../plan/pending/a-program-keeps-the-simple-forms-of-julia.md) ([Parser.gl](../../compiler/Parser.gl), [Note.gl](../../compiler/Note.gl), [Printer.gl](../../compiler/Printer.gl),
[Condition.gl](../../compiler/Condition.gl)). **That a program can have `f(x) = x`: the owner, 2026-12-24. The other points are proposals of the assistant, and the owner approved them with the plan.** `area(box) = …`, `total += x`,
`low <= x < high`, `for i in 1:3, j in 1:2`, `2x`, `0x1f`, `a ≤ b`, a mark such as `@inbounds` and a text above a definition have the meaning of Julia ([the short forms](../package/compiler/language.md#the-short-forms)).

- **The tree is that of the long form.** A note beside it names the written form, as it does for `1_000` ([decision 39](#39-a-comment-stands-beside-the-tree)). The key of the code comes from the tree, so an edit of the form alone compiles nothing
  and runs no test. The checker, the facts and the machine code learn no new form but the next two.
- **In code for a macro, a function with a name always keeps its form,** and one without a name does too ([decision 328](#328-a-function-in-code-for-a-macro-keeps-its-written-form)). There, a note also names `f(x) = begin … end`, and the word `function` of a function inside another one, because Julia gives a macro another tree for each form. In the code of a
  function, both are the same local function, and one with many lines prints with the word `function`.
- **A value that the long form names two times is a node of its own, `NODE_KEPT`.** `low <= read(file) < high` is `low <= (kept 1 read(file)) && (kept 1) < high`. The first use runs the value, and the second one reads the result. A name or a
  literal needs no such node, but the list of an index with an `end` always gets one: in `items[end] += change()`, Julia reads the variable `items` one time, also when `change` gives it another list. So the order of the steps is that of
  Julia, and the machine code needs no memory for the value.
- **Rejected: a hidden variable for this value.** A `provides` has a table of variables of its own, the default value of an argument has none, and a hidden assignment in a call has the form of a keyword.
- **Rejected: no calls in the middle of a chain.** In the packages, almost half of the chains have a call there.
- **A `break` in a loop with more variables ends each loop of the head,** so its node has the count of the loops. The variable of an outer loop can get no new value: Julia gives it its value again in each pass, and a loop in a loop does not. A list
  has the same rule ([decision 350](#350-only-the-element-changes-a-variable-of-a-list-and-only-the-last-one)).
- **A mark changes nothing.** The compiler finds itself which method it copies into a caller. An index without a check can crash the run. `@noinline` stays the one mark that the compiler obeys.
- **Both forms are right, and the guide of the agent prefers none.** `show` and the files in git have the written form. **Rejected:** only the long form in the store, so that an author gets another text back than the one they wrote.
- **A side part of a method keeps its form too.** The store has a `requires` as a text with a mark for each argument, and the compiler finds the marks with its own lexer. `2x` is `2(e1)` for the name `e1`, so the printer writes such a definition
  again when it gets its parts back.
- **Some forms stay refused,** each with a message of its own: `- 2x` and `!2x`, which Julia reads as `(-2) * x` and `(!2) * x`; `≤` as a function; `0x1p3`; two marks in one place; and a
  text with a value above a definition.
- **Shown by:** [SimpleFormTest.jl](../../test/SimpleFormTest.jl), which runs each form in Giulia and in stock Julia, [PlaceOrderTest.jl](../../test/PlaceOrderTest.jl) for the order of a place and its new value, [ShortFormServerTest.jl](../../test/ShortFormServerTest.jl), where an edit of the form alone compiles nothing, the tests of the forms in [ReaderTest.gl](../../test/ReaderTest.gl) and [PrinterTest.gl](../../test/PrinterTest.gl), and the random
  comparisons `reader`, `printer` and `language`.

## 242. One expression gives its value, and a block of lines gives a value only with `return`

**Built** in step 3 of [the plan of the simple forms](../../plan/pending/a-program-keeps-the-simple-forms-of-julia.md) ([Parser.gl](../../compiler/Parser.gl), [Note.gl](../../compiler/Note.gl)). **The owner** decided it. On 2026-12-22, about a method:
"ok, I agree, keep the Giulia way" ([decision 131](#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none)). On 2026-12-29, the question was: "one expression behind `=` or `->` is the value, and a block of lines, also a `let`, needs `return`?", and the
answer was: "Yes, I agree with the proposed return rule".

```julia
double(count) = 2 * count                       # one expression gives its value
name_size(count) = count > 9 ? "many" : "few"
set_count!(box, count) = (box.count = count)    # an assignment gives the value behind its `=`
add_line = line -> (push!(lines, line); length(lines))

area(box) = let width = box.width               # a block of lines needs a `return`
    return width * box.height
end

function find_cost(order)
    rate = let day = order.day                  # at another place of a value, the last statement gives the value
        find_rate(day)
    end
    return rate * order.size
end
```

- **A block of lines** is the block of a `function` and of a `do`. It is also a `begin`, an `if`, a `try` or a `let` directly behind a `=` of a function or a `->`, in parentheses too, in one line too, and with a mark such as `@inbounds` before it.
- **One expression** is each other value there, also `a ? b : c` and `(a; b)`.
- **An index in a line of its own** is a statement when it calls a method of the program, as in `request[]`, because it is a call as `read(request)` is. An `items[1]` that calls no method stays an error, so it still names a forgotten `return`. This point
  is a proposal of the assistant.
- **A block that is a part of an expression is no block of the function,** so it keeps its last value:

```julia
is_wide(box) = box.width > 0 && (let half = div(box.width, 2); half > 10 end)
find_half(box) = box.width > 0 ? (let half = div(box.width, 2); half end) : 0
get_half(box) = return let half = div(box.width, 2); half end
```

- **Why:** a forgotten `return` is an error with its line: "nothing uses this value; write `return` before it". A function that runs for its effect gets no value by accident. The arrow functions of JavaScript, the lambdas of C# and the functions of Kotlin have the same rule: one
  expression gives its value, and a block needs a `return`.
- **Rejected: the last value is the result, as in Julia.** It was step 2 of the plan. Each function that ends with a call then depends on the result of this call. 34 functions of the compiler end with a call that leads back to them, only for the effect, and one of
  the functions in each such circle then needs a written result type.
- **Rejected: a `let` behind a `=` gives its last value.** Then a `let` and a `begin` at the same place have two rules.
- **Cost:** a program of Julia needs a `return` in such a block. The use of a value that does not exist is an error before the run, which names the `return`. Giulia never gives another value than Julia.
- **Shown by:** `test_reader_takes_a_block_behind_an_arrow_with_a_return` of [ReaderTest.gl](../../test/ReaderTest.gl), `test_checker_names_the_return_of_a_block_without_a_value` of [CheckerTest.gl](../../test/CheckerTest.gl), and [BlockValueTest.jl](../../test/BlockValueTest.jl), which
  runs both forms in Giulia and in stock Julia.

## 243. A block as a value is some steps before a hidden variable

**Built** in step 3 of [the plan of the simple forms](../../plan/pending/a-program-keeps-the-simple-forms-of-julia.md) ([BlockValue.gl](../../compiler/BlockValue.gl), [Checker.gl](../../compiler/Checker.gl), [Parser.gl](../../compiler/Parser.gl),
[Reader.gl](../../compiler/Reader.gl)). **The owner approved the plan with its proposals.** A block, an `if`, a `?`, a `try`, a `let` and an assignment stand in the place of a value, as in Julia ([a block with a value](../package/compiler/language.md#a-block-with-a-value)).

- **The tree of the text keeps the block at its place,** so the printer writes what the author wrote. The check works on a second tree, which has a `NODE_STEPS` there: the statements of the block, and then the value. The machine code writes the
  steps, and it learns nothing else.
- **Each path writes its value into one hidden variable.** So the rules for the types of the paths are those of a variable, and each path knows what its test says. A path that ends with a `return`, a `break` or an exception writes nothing and gives
  no type. **Rejected: a node with a type of its own for the paths.** It needs the same rules a second time, in the check, in the facts and in the machine code.
- **Paths with two types that no variable can have are an error,** and the message names both. **Rejected: `Any`,** as Julia computes it. Then a wrong path is found only in a run, and each use of the value is slow.
- **The steps are no closure.** A `return` leaves the function and a `break` leaves the loop, as in Julia, and the block costs no object.
- **An assignment in a call, a tuple, an array or an index needs a `;`,** as in `f((a = 1;))`. Both languages read this form in the same way. **Rejected: `f((a = 1))`.** One pair of parentheses less makes it a keyword, and a reader does not see it.
- **A `let` and a `local` make new variables, and the check gives each one a place of its own.** `let count = count + 1` reads the older `count` first. A `local` stands before each use of its name in its block, so one name has one meaning in a block.
  **Rejected: each order that Julia takes.** Julia looks at the whole block for a `local`, so a use before it reads a variable without a value.
- **Each value of a `let` belongs to the scope around its variable, as in Julia.** `let width = (count = 3)` gives the function a variable `count`. A block that is no scope computes the value first, and the block of the `let` stands behind it. Each later variable stands in a `let` of its own (`make_nested_let`), so its value sees the variables before it and none that only the block assigns. **Rejected: only the first value is computed around the block,** because a closure in a later value then shares a variable with the block, and gives a value that Julia does not give. **Rejected: each value belongs to the `let`.** Then `@isdefined(count)` behind the `let` says silently that the function has no such variable.
- **A block behind `->` or `=` with lines of its own is the block of the closure,** and it needs a `return` for its value ([decision 242](#242-one-expression-gives-its-value-and-a-block-of-lines-gives-a-value-only-with-return)).
- **Shown by:** [BlockValueTest.jl](../../test/BlockValueTest.jl), which runs the forms in Giulia and in stock Julia, the tests of the blocks in [ReaderTest.gl](../../test/ReaderTest.gl), [PrinterTest.gl](../../test/PrinterTest.gl) and [RequestTest.gl](../../test/RequestTest.gl), and
  the random comparisons `reader`, `printer` and `language`.

## 268. A call that selects its method in the run takes the exact code of a line

**The owner** decided on 2026-12-26, in [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#22-the-exact-codes-the-design-for-the-owner): the codes come from the lines
[`precompile`](#263-a-line-of-the-text-names-the-types-for-which-a-method-has-a-code-of-its-own), at most 256 lines give one method a code, and an edit compiles the new codes at once. The other points are choices of the assistant.

- **The block of a call names the exact codes.** The run selects the method as before. Then it compares the types that it found for the type parameters with the lists in the block, and it keeps the entry of the code in the
  table for the types of the values. So the lists cost time only at the first call with some types. **Rejected: a method of its own for each list,** as `peek(cell::Cell{Any})`. Then the lists take part in the
  selection, and a call without a winner could get one.
- **The compiler asks the lines of one method, and not the codes of the program.** `ASK_LINE_CALLS` gives the calls that the lines name for a method. So a new line for `peek` changes only the calls that can select
  `peek`. **Rejected: each exact code that the program has.** The callers of all methods decide this, so an edit in another place would change the code of a call.
- **Only the types of the type parameters choose the code,** because the code depends on nothing else. So a line with `DataType` for an argument `::Type` also serves a call with a `Union` there. **Rejected: each type of the
  list must fit.** Then the JSON editor needs a line for each kind of type that one method gets, all for one code.
- **A tuple has one code for all tuples, when the method does not use its type.** The selection in the run knows a tuple only as `Tuple` or `NamedTuple`. So a line with `Tuple{Int,Int}` in the place of `T` also gives the code
  for `Tuple`, when the trees of both codes are equal except in the types of the arguments. This code is that of a method with the argument `::Tuple`. When the method uses `T`, the general code runs and the line has a
  warning. **Rejected: the code for `Tuple` in each method.** Its `string(T)` gives `Tuple`, and Julia gives `Tuple{Int64, Int64}`. **Rejected: an error.** Julia compiles a method for this line, and a call that knows the
  type of the tuple before the run, and not the type of another value, takes the code.
- **A line with `Val` is an error.** No value has the type `Val` itself, and the type `Val{1}` is not in the language yet.
- **The limit counts the lines, in the order of their names.** The lines behind the first 256 give no code and have a warning. The owner chose this in place of a limit for all exact codes of a method: a new caller
  in another place takes the code of no line away.
- **A line calls the exact code of its types.** So an error of the method blocks the line, as it blocks each other caller.
- **A call takes no exact code that has a step which stops the run for its types.** For `cell.value + 1` with a `Vector`, the general code throws a `MethodError`, which a `catch` takes, and the exact code ends the run. For a
  `for` over a number, the general code even goes on. So with such a code, a line could stop a program that runs without it. The line has a warning. **Rejected: only the steps that no `catch` takes.** The answer about a
  code does not say which kind a step has, and a code that stops needs no speed. **What stays open:** a method that the exact code calls with known types can have such a step, and then the run stops there, as after each
  other call with known types. The warning stands at the code of this method.
- **All entries of a block give a result in one form.** An exact code can give an `Int` where the general code gives a value of an open type. Then each entry of the block gives its result in a box.
- **Shown by:** "a call takes the exact code of a line precompile", "the exact codes that the lines give", "a type parameter as a value in the exact code of a line", "a line that names a function", "a line for a tuple", "a line and the errors of its method" and "at most 256 lines give a method an exact code" in
  [GeneralCodeTest.jl](../../test/GeneralCodeTest.jl), and the random programs of [LanguageComparison.jl](../../test/LanguageComparison.jl), [ExecutableComparison.jl](../../test/ExecutableComparison.jl) and
  [InstanceComparison.jl](../../test/InstanceComparison.jl), which have such lines.

## 269. `typeof(f)` is the type of a function at each place of a type

**Built** ([Reader.gl](../../compiler/Reader.gl), [Type.gl](../../compiler/Type.gl), [ClosureCheck.gl](../../compiler/ClosureCheck.gl)). **The owner** decided on 2026-12-27, in
[the plan of the forms of Julia](../../plan/pending/the-language-takes-more-code-of-julia-as-it-is.md#14-a-method-that-selects-by-a-function), that Giulia takes `::typeof(f)`, and that a delete of the function leaves the method with an error. The other points
came with this way as proposals of the assistant.

```julia
function change(::typeof(insert), items::Vector{Int}, value::Int)
    return insert(items, value)
end
change(insert, [1, 2], 3)
```

- **No rule for the selection is new.** A function as a value had the type `Typeof {insert}` before, below `Function`, and the selection, the layout and the run process know it. Only the text of a program could not name it.
- **The type is one name at each place,** as each type with braces is. So a slot is `change(Typeof {n}, Vector{Int}, Int)` with the number `n` of the function, and a rename changes no text in the store. A person and a command write
  `change(typeof(insert), Vector{Int}, Int)`. **Rejected: `change(insert, …)`,** which reads as a type with this name.
- **It stands where each type stands.** A type parameter puts the type of a function at each of these places already. **Rejected: only in the head of a method,** as `Type{Label}`. This saves no code, and needs a message for each other place.
- **The name is a use of the function,** as `Point` in `f(point::Point)` is one of the struct. After a delete, the method has the error "`insert` was deleted", and `bind` repairs it. **Rejected: the delete takes the methods away too.** Then
  an edit deletes code that nobody named.
- **The check of the type asks whether the function exists, and not for its methods.** So a new method of `insert` checks no method with `typeof(insert)` again. A function without a method has a type too, as in Julia.
- **The name is that of a function that is a value.** `typeof(Point)` of a struct is `DataType` in Julia, and `typeof(LIMIT)` of a constant is the type of its value. The error names the type to write. **Rejected: the type of Julia.** The text of a type then
  hides which type it is, and an edit that makes a struct from a function changes the meaning of the method without an error.
- **`typeof(x)` of a variable keeps its three places,** the braces of `new` and the `Tuple{…}` of `hasmethod` and `invoke`. There, a name without a variable is a function.
- **In an own method of an operation, the type counts as `Function` does,** because no call with a function has a meaning in the language. The second argument of `Base.show` stays without it.
- **Rejected: another text for the same thing.** `Val{:insert}` works without this form, but a symbol is no use of the function, so a rename and a delete do not reach it. A function of its own for each selected function, as `change_insert(…)`, needs a call that
  names it, so a function that only the run knows has no way. One method with a test for each function puts methods of many files into one text.
- **Shown by:** [FunctionTypeTest.jl](../../test/FunctionTypeTest.jl), which compares each place, the order of the selection and random methods (`compare_function_selections`) with stock Julia, [FunctionTypeServerTest.jl](../../test/FunctionTypeServerTest.jl), "the type of a function names the function" in
  [BinderTest.jl](../../test/BinderTest.jl), "a method that selects by a function" in [MergeTest.jl](../../test/MergeTest.jl), and the comparison of the readers.

## 270. Regular expressions have an own engine, and a literal has machine code of its own

**The engine and the literals are built, the machine code of the literals is not** ([the design](../../plan/pending/the-language-gets-the-values-of-julia.md#the-design-of-the-regular-expressions-part-45)). **The own engine and the machine code for the literals: the owner,
2026-12-27.** This took the place of the decision of 2026-12-17 to use PCRE2, the C library that Julia uses.

- **The engine is code of the library.** It reads a pattern into a tree, writes steps from it, and goes through the steps. `Regex(text)` for a text that only the run knows uses it.
- **A literal `r"…"` is known at the edit.** So the library writes a function from it, and the compiler makes machine code of this function, as of each other one. At a limit of its steps or of its depth, the function gives
  up and the engine repeats the search.
- **Why no PCRE2:** each executable with a pattern gets 656 kB more, and the run process has 318 kB today. A pattern then has memory outside of the program, so the run process needs a table and a rule when to free it.
  `explain`, a profile and the facts of a method stop at the C function. The source of PCRE2 is also not on this computer.
- **Rejected: the file `libpcre2-8.so` of the system,** because its version depends on the machine. This is the reason of [decision 56](#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies) against utf8proc.
- **Rejected: only the engine, without machine code.** For the patterns with groups, the engine needs 2.4 to 5.6 times the time of PCRE2, and machine code 1.3 to 1.6 times.
  The probe is [regular-expressions-as-machine-code.jl](../../probe/regular-expressions-as-machine-code.jl).
- **Cost, accepted by the owner on 2026-12-27:** a form that the engine does not have, such as a recursion, is an error with a clear text. The engine adds 162 kB to an executable, and the slowest
  case, a heading of Markdown, needs 11 times the time of PCRE2 without the machine code of its literal. The machine code of a literal
  has 1.7 kB for the middle pattern of the editor, and 268 kB for all 115. The search for a text that is not there needs 4.4 times the time of PCRE2.

## 271. Behind a blocked call, an error counts only when it holds for each type

**Built** ([GeneralCheck.gl](../../compiler/GeneralCheck.gl), "the messages behind a blocked call"). **That a method without an own error gets no message behind a blocked call: the owner, 2026-12-27. The way: a proposal.**

A definition that calls one with an error is blocked, and the checker does not know what this call and each later call gives. Some rules of the checker still took such a value for one of a known type. So
`count(items[2:end])` behind a blocked call had the error "there is no count(Item)", because `2:end` without a type counted as one number. In the check of the whole editor, 25 correct methods had such a message.

- **A second check decides which errors stay.** A function with a blocked call and an error is checked again, on a copy of its tree, with the hidden type in the place of each type that is not known. This is the
  own check of a method with type parameters ([decision 174](#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)), for which each rule knows what an unknown type means. An error stays when both checks find it.
- **The second check changes nothing else.** The code, the numbers of the fields and the called definitions come from the first one.
- **A call that never comes back has no known type in it.** The node of such a call has the type `nothing`, because its code gives no value. No value has this type, so `stop_here(1).size` is no error, also in the own
  check of a method with type parameters (`keeps_unknown_type`).
- **A right program pays nothing,** and also not a blocked function without an error.
- **The hidden type wins against each other type** when a variable gets values of two types. So the type of a variable only grows, and the passes of a check end. Before, `nothing`, an unknown value and an `Item` in one loop
  gave another type in each pass, and the check of a method with a type parameter did not end.
- **An operation in a condition with a value without a type has no step.** A `provides` can ask about the result of a method whose body has an error, and a `maintains` about a field whose type does not exist. The check still looks for the
  own errors of such a condition, for example a call that prints. So each value of the operation has its steps, and the operation itself has none (`takes_unknown_value` in [Summary.gl](../../compiler/Summary.gl)). One place says this for
  each operation of the language, so a new operation needs no case of its own. A method without an error never comes to this place.
- **Rejected: a case for an unknown value in each rule of the first check.** The search below found six kinds of wrong rules. The next new rule would bring the fault back.
- **Rejected: no error of its own for a blocked function.** Then an agent that writes two wrong functions sees the second error only after it repaired the first one.
- **The limits:** code behind a blocked call that never comes back has the errors of code that runs. And an own error of a value that flows back to itself in a loop, or of some closures, can wait until the call is no longer blocked.
- **Shown by:** the tests "behind a blocked call" in [CheckerTest.gl](../../test/CheckerTest.gl), "a condition can ask about a value whose type has an error" in [TypeQuestionTest.jl](../../test/TypeQuestionTest.jl), and the random comparison `own-errors` ([ErrorComparison.jl](../../test/ErrorComparison.jl)). A search also hid the result of each call
  of a program in turn. In the 44,377 checked bodies of the editor, the old checker gave 69 different false messages for 67,896 hidden calls. With the second check, a wider search gives none
  for 195,951 hidden calls: it also hides the calls of a value and those that the language answers itself.

## 272. A function whose table would hold addresses is compiled a second time, without tables

**Built** ([Llvm.gl](../../server/Llvm.gl), [Llvm.jl](../../src/Llvm.jl)). **The owner** approved the repair on 2026-12-27. **The way: a choice of the assistant.** When the object file of a function has a
section that is not only read, the server gives the same text to LLVM again, with the attribute `no-jump-tables` for each function in it.

- **Why:** LLVM makes a table from a chain of comparisons whose branches give constants. When each entry of the table is a text, LLVM writes the distances to the texts, and a block can hold them. When a number inside the chain
  has no constant of its own, because its branch calls a function or the numbers have a gap, LLVM keeps the addresses. They need the section `.data.rel.ro`, which a block can not have
  ([GAR-CODE-HOLDS-NO-ADDRESS](../rule/architecture-invariants.md#gar-code-holds-no-address)). Two more forms do the same: a chain whose last branch reads from memory, as the table does, and with LLVM 23 a chain whose last branch can never run.
- **The rule is about the section and not about the form of the function,** because LLVM decides about the table, and another version can decide in another way.
- **The same text gives the same block.** Only the object file decides about the second compile, and the object file depends only on the text, the processor and the version of LLVM. So the key of a block stays the hash of its text.
- **Only the function with the fault pays:** one more compile, about 8 ms on average, and a chain without a table, which needs about 11 ns in the same C program. The other functions keep their bytes. On 2026-12-27, none of the 5,397 functions of the compiler and the server needed it.
- **A section that stays** after the second compile gives the message "Giulia can not make the machine code of …", which names the function and the section. It does not say "a fault in the server". No program is known that gets it.
- **Rejected: no tables in any function,** with the option `-switch-to-lookup=false` of LLVM. Of the 5,397 functions, 37 change, and the code gets 201 bytes smaller of 4,426,978. But a chain of 16 numbers needs about 7.4 ns for each call in
  place of 1.5 ns when the numbers come in no order, and 1.5 to 2.0 ns in place of 0.9 ns when they come in order. These times are of a small C program that calls code of LLVM 23. Stock Julia keeps the tables, so Giulia would be slower there.
- **Rejected: blocks with addresses.** The store would keep a list of the places of the addresses, the server would write them for its code memory, and an executable would write them at each start or get them from the linker. The
  rule that a block holds no address would end for a form that is rare. Nobody measured this way.
- **Shown by:** "a function whose table would hold addresses is compiled a second time, without tables" in [CodeTest.jl](../../test/CodeTest.jl), and "a chain whose table would hold addresses gives the texts of stock Julia in both
  servers and in an executable" in [BuildTest.jl](../../test/BuildTest.jl).

## 273. A macro is a function whose name starts with `@`, and a call of a macro is a thing

**Built: the forms, the things and the parser for a program.** No macro runs yet. **The type `Code` with the tree of `Expr`: the owner, 2026-12-27. That a program can call the parser of Giulia: the owner, on
the same day. All else: a proposal** of [the plan of the macros](../../plan/pending/the-macros-are-a-program-of-their-own.md#16-the-design-of-step-2). [Decision 11](#11-no-global-state-and-no-macros-for-now) says why the macros are a
program of their own.

```julia
macro wrap_at(limit, target)
    return quote
        function wrap(position::Int)
            return rem(position, $limit)
        end
    end
end

@wrap_at 100 function wrap end
```

- **A macro has methods, tests and a group as each other function.** The name `@wrap_at` is its only difference. **Rejected: a kind of thing of its own,** because each part that handles a function and its methods then needs a second
  case.
- **A call between the definitions is a thing without a name, and it is the owner of what it defines.** So `wrap` has a number, a name and methods, and `rename` and `merge` work for it, while its text stands in the call. **Rejected: the
  call as a text of the function `wrap`,** because one call can define many things, or none.
- **An agent does not write the number of a call.** The call that defined `wrap` before is the same call after an edit. Only for a call that defines nothing, `show` writes the number behind the name of the macro.
- **A name in a `quote` means a thing of the program that gets the code,** and the content of the macro holds the number of the thing. So a new name for `position` in the main program changes no macro.
- **A value of a `$` is a name with a number in the tree,** such as `$11`, and its code stands behind the code of the `quote`. So a `$` can stand in a type or in the head of a function, and no other kind of node changes.
- **`parse_code` is the parser of the compiler, on a branch that a store makes when a merge asks for it**
  ([the parser as a function for a program](../package/parser/parser.md#why-it-works-in-this-way)). **Rejected: a second parser in the library.**
- **Code as a value has the rules of the language.** `parse_code` gives the tree that the compiler has, so the code of `x -> x` is a function with `return x`. **The owner** decided this on 2026-12-30: "Giulia is one language with one set of rules". Only
  `parse_written_code` and `convert_julia_code` know the form of Julia, each in a file of its own.
- **A text with more than one statement has the head `:toplevel`,** as in Julia, and a text with one statement has the code of this statement. In Julia, `a; b` in one line is a `:toplevel` inside of the outer one. `parse_code` gives one list,
  because both texts have one meaning. **Rejected: a list `Vector{Any}`,** because the result of `parse_code` is then no code for some texts.
- **`parse_written_code` gives the text as it was written,** for an editor: the tree of `Meta.parseall` without the numbers of the lines. **The owner** approved it on 2026-12-29 with
  [the plan of the written text](../../plan/pending/parse-code-gives-the-text-as-it-was-written.md). It finds the written form in the text, at the places that each node of the parser has, so the tree of the compiler gets no mark. **Rejected: only
  the written tree,** because a program that runs code must then bring each short form back to its meaning. **Rejected: an option of `parse_code`,** because each executable then holds the code for both trees.
- **A comment is a part of the list of statements in the written tree,** so a program that walks over the statements meets it at its place. The tree of the compiler has no comments
  ([decision 39](#39-a-comment-stands-beside-the-tree)). **Rejected: a list of comments beside the tree,** because `Code` then needs its place in the text, and a name or a number as a statement has no `Code`.
- **A statement that is not in the language is its text in the written tree,** a `Code` with the head `:error`. **The owner** chose this on 2026-12-29. The parser learns none of these forms. **Rejected: an error for the whole text,** because one
  `using Dates` then hides each other statement from the reader of the file.
- **Cost:** a program that takes the parser gets 1,703 definitions, and its executable gets 759,680 bytes larger when it calls `parse_code`, or 800,512 bytes when it calls `parse_written_code`. A program without it has no cost.
- **Shown by:** [MacroTest.gl](../../test/MacroTest.gl), [MacroCallTest.gl](../../test/MacroCallTest.gl), [MacroServerTest.jl](../../test/MacroServerTest.jl), [ParseCodeTest.jl](../../test/ParseCodeTest.jl), [WrittenCodeTest.jl](../../test/WrittenCodeTest.jl), and random programs with
  macros in [LanguageComparison.jl](../../test/LanguageComparison.jl), which the parser of Julia reads too.

## 274. An abstract type has methods, and a constant has none

**The owner** decided on 2026-12-27 that a program can have methods of an abstract type, as in Julia. The other points are proposals of the assistant in
[an-abstract-type-has-methods.md](../../plan/done/an-abstract-type-has-methods.md).

```julia
abstract type Shape end
struct Round <: Shape
    size::Int
end
function Shape(size::Int)
    return Round(size)
end
```

- **The method belongs to the thing of the type,** as [a method of a struct](#109-a-method-of-a-type-is-a-method-of-its-struct-and-the-default-constructor-is-one-of-them) does. So a new name of the type is the new
  name of its methods, and `delete` and `move` of the type take them with it. An abstract type has no default constructor and no `new`, because it has no value of its own.
- **A struct and an abstract type can have one name,** as two structs can. A whole text then needs the number in the method, because without it the method could belong to both, and the edit is refused.
- **Why:** the compiler could call such a method already, and Julia programs use the form to select a struct for a value. Only the edits refused it. But a merge takes the version of each thing by itself. When one
  branch made an abstract type of a struct, and the other one wrote a method of the struct, the merge gave a program that `set` refuses. `save` then left the method out of the file `numbers` without a word,
  and no store could load the files.
- **A method of a constant is a conflict of the merge.** One branch can write a constant in the place of a function while the other branch writes a method of it. Julia refuses a method of a constant, so no rule can keep both
  edits. The conflict has the slot of the method. `giulia merge agent main 'limit(Bool)'` takes the constant and deletes the method.
- **`save` refuses a program that no load could read,** and it changes no file. `print_files!` marks each definition that gets a line in `numbers`, so the check needs no second look at the text. The error names the
  definition. Only a store in which an older version of Giulia merged can have such a program, and `delete` of the method repairs it.
- **A git branch that follows a branch does not stop at such a program.** Its commits come in the order of the programs, so one program without a commit would hold back all later ones. A load skips the commit and says so.
- **Rejected: a conflict of the merge for an abstract type too.** An agent would then have to answer a question that Julia does not have.
- **Rejected: a `save` that loads its own files.** For 10,000 functions, a first load has 36.7 G instructions and a save after an edit has 1.15 G.
- **Shown by:** the tests "a method of an abstract type" and "a constant that has a method in a program of an older version" of [BinderTest.jl](../../test/BinderTest.jl), "a method of an abstract type" of
  [LoadTest.jl](../../test/LoadTest.jl), "a struct that is an abstract type in one branch and gets a method in the other one" and "a function that is a constant in one branch and gets a method in the other one" of
  [MergeTest.jl](../../test/MergeTest.jl), "a merge gives an abstract type a method, and an agent decides about a method of a constant, as in the server in Julia" of
  [NewServerTest.jl](../../test/NewServerTest.jl), and "the methods of an abstract type are those of stock Julia" of [GeneralCodeTest.jl](../../test/GeneralCodeTest.jl).

## 275. `Union{}` is a value with a type of its own

**Built** in [Reader.gl](../../compiler/Reader.gl), [TypeMatch.gl](../../compiler/TypeMatch.gl) and [MadeType.h](../../runtime/MadeType.h) by step 1 of
[a-program-has-missing-and-the-empty-union.md](../../plan/pending/a-program-has-missing-and-the-empty-union.md). **The owner** decided on 2026-12-27 that the language gets `Union{}`. **The form is a proposal.**

The editor uses `Union{}` as a mark for "no document type", for example as the default value of a keyword with the type `Type`.

- **It is the union without members.** Each rule for a union holds: all its members stand below each type, so `Union{} <: T` is `true`.
- **As a value, its type is `Core.TypeofBottom`,** the fourth type below `Type`. **Rejected: the type `Union`.** `Union{} isa Union` is then `true`, and a method `pick(::Union)` takes the value. Julia has another answer for both.
- **No program can write the name of this type.** The editor does not use it, and in Julia it is no name of `Base`.
- **`Vector{Union{}}` and `Box{Union{}}` are types,** because `T[]` and `Box{T}` are correct in a method that gets `Union{}` for `T`. No place of a value has this type: a field, an argument, a keyword and a result with it are an error.
- **A tuple type with such a part ends the run,** and no `catch` takes this end. Julia throws an `ErrorException` there. The message names the type, because a program that a converter wrote can make it by mistake.
- **`Vector{<:T}` gives `T` no type for a `Vector{Union{}}`,** as in Julia: the limit has no lowest type to give. So `f(items::Vector{<:T}, value::T) where {T}` takes `f(Union{}[], 1)` with `Int` for `T`.
- **Shown by:** [EmptyUnionTest.jl](../../test/EmptyUnionTest.jl), which compares each use with stock Julia.

## 276. An operation that gives `missing` in Julia ends the run

**Built** in [Type.gl](../../compiler/Type.gl), [LanguageMethod.gl](../../compiler/LanguageMethod.gl) and [OpenOperation.h](../../runtime/OpenOperation.h) by step 2 of
[a-program-has-missing-and-the-empty-union.md](../../plan/pending/a-program-has-missing-and-the-empty-union.md). **The owner** decided on 2026-12-26 that `missing` is a value to store, to print and to compare with `===` and `isequal`, and that an
operation on it ends the run. **The form is a proposal.**

In Julia, `missing == 1` gives `missing` and no `Bool`. The editor uses `missing` as a mark that no other value can be, and it asks for it only with `===` and `ismissing`.

- **`Missing` is a struct without fields that the compiler defines,** as `WeakRef`. The library has the constant `const missing = Missing()`. The run process knows the type by the kind of its description.
- **An open `==` has the same code as before.** The code compares numbers itself, and it asks the run process for each other pair of values. The run process finds `missing` there, and it ends the run.
- **`catch` does not take the end.** The program is correct in Julia, so an exception would give another result in silence.
- **Rejected: all rules of Julia.** Each open comparison then gives a `Bool` or `missing`, so each `if a == b` with open values needs a second test. This way can still come later, because only an end of the run changes.
- **Rejected: a struct of the library with own methods of `==`, `<` and `!`.** The language gives no way to end the run that no `catch` takes, and each open `==` of each program gets three more methods.
- **`Missing` stands first in a union,** and `Nothing` next, as in Julia. So a new array of `Union{Missing,Int}` holds `missing`.
- **A place such as `Union{Missing,Float64}` changes a number** into a `Float64`, as `Union{Nothing,Float64}` does.
- **A type parameter beside `Missing` can stand alone** when the program has a method for `Missing` itself. `nonmissingtype(::Type{Union{Missing,T}}) where {T}` gives `T`, and only for `Missing` this `T` has no type. The method `nonmissingtype(::Type{Missing})`
  takes this call. When an edit takes this method away, the first one has the error again. The rule holds for each function and each union.
- **A test with `===` and the only value of a type tells the type of the variable,** as `=== nothing` does, and it holds for each such type, also for a struct without fields of a program. **The owner** on 2026-12-30: "Yes, I agree with way A". So `first = size` behind `size === Absent()` gives `first` the type
  `Absent`, and `first = 0` after it is an error that names the form `first::Any = …`, as it is behind `size isa Absent`. *Rejected for now:* `first` gets the union type of `size` by itself, and the rule only for `nothing` and `missing`.
- **The limit:** a program method such as `==(first::Label, second)` takes `Label(1) == missing`. In Julia, this call has no winner.
- **Shown by:** [MissingTest.jl](../../test/MissingTest.jl), and [OperationComparison.jl](../../test/OperationComparison.jl), which gives `missing` to each operation beside each other kind of value.

## 277. The last search before a run stops empties a row of pages

**Built** ([Machine.c](../../runtime/Machine.c)). **The owner** approved the build on a branch on 2026-12-27. **The way: a proposal.** When a run needs free pages in a row and a normal search gives no such row, one more search
starts before the run stops. It chooses a row of as many pages as the run needs, moves the values out of these pages, and moves no other value.

- **Why:** a large value needs free pages in a row and never moves. A normal search moves only the values of pages that are less than half full, so its free pages can lie between pages that stay. One request of the server stopped at 4 GB with
  1.55 GB in free pages.
- **Which row:** each page has a cost in free bytes. A page in use costs the bytes of its live values, because they take the room of other free pages. A free page costs all its bytes, because it can not take values then. A row with a
  large value, or with a page that can not move, is no choice. The search takes the row with the lowest cost, and only when all free pages together have as many bytes.
- **Rejected: move all small values from the last page to the first.** This was the first form. It needs a free page before the page that moves. In the trial, 48 pages were in use, each of them partly, and the 16 free pages came after them. So
  nothing moved, and the run stopped.
- **Rejected: move the values of all pages, as with `GIULIA_MOVE_ALL`.** The moved values go into the first free pages, which can break the only long row. It also copies all live values, and the row needs only a part of them.
- **What it gives,** measured on 2026-12-27 with 300 random runs that keep arrays of 1 to 250 numbers and replace them all the time. In 258 of the runs, 8 to 48 of 1,000 arrays are large, with 17 to 217 kB. The measure tried sizes of the
  memory that grow by 6 %, and took the first one in which the run ended. 237 of the 258 runs end with less memory than before, in the median with about 10 % less and at best with 25 % less. No run needs more. The 42 runs without a large array need the same.
- **Cost:** a run that comes to this point pays for one more search, also when it stops then. A run whose live values nearly fill its region can start such a search for each large value. All tries of the measure above, most of them
  near the limit, needed 18.8 s in place of 13.8 s. A run that always finds a row pays nothing: in the exact measures, no program and no request needs more
  instructions than the spread from run to run. The small run process has 384 bytes more of code, and each executable keeps its size.
- **Proof:** a normal run seldom comes to this search, so a trial version of the run process emptied a row in every second search. With the check of the memory, 584 calls of random programs gave the results of stock Julia, and `LanguageTest`,
  `TaskTest` and `ClosureTest` passed.
- **What stays:** with no free page at all, no value can move, and a row between two large values can be too short.

## 278. A store runs its own `giulia`

**Built in [Server.c](../../runtime/Server.c), [Seed.gl](../../server/Seed.gl) and [Server.gl](../../server/Server.gl). That each store keeps its own `giulia`, and that a warning comes when `giulia` is older
than its source: the owner, 2026-12-27. The way: a proposal.** A start of a store that has its own server goes on in the file `giulia` in the folder of the store. A program with another version replaces this file
only when it is the version that the server needs. [seed.md](../package/server/seed.md#the-program-giulia-of-a-store) has the rules.

- **Why:** a store keeps its server when the clone gets a new version, and nobody tests a server with the `giulia` of another version. Three faults came from this on 2026-12-27:
  - A store of 2026-12-24 with a newer `giulia` answered each command with the usage text, because the form of a request had changed (fault 232).
  - After a compile of `giulia` in the clone, a server that ran from this file could start no test and no instance (fault 233).
  - An older `giulia` started a new store with the server of a newer source, and the first command failed with `could not load symbol`.
- **Why C chooses the program:** the server of an older store does not know the rule. The C code of the clone runs before it, so the rule also holds for the stores that exist.
- **Why one file in the folder of the store, and not a second one in `server/`:** the store has this file already, and the client of an agent is the same file. So the client and the server always have one version.
- **Why the variable `GIULIA_CLONE` has the number of the process:** the later rounds of a first start need the folder of the clone, and the program of the store does not know it. The number stays the same when
  the start goes on in another file, so the start ignores a value that a person set. The server removes the variable before it is ready, so no program of a person sees it.
- **Rejected: a refusal in place of the warning.** `giulia` with other options of `cc` has another version, and it works.
- **Rejected: a search for the right version in a store without `server/runtime-version`.** The start of another version writes the only trace, the maker in `server/source`, again.
- **Cost:** a start of an existing store ran 776 to 780 million instructions in user mode in place of 772 to 774, which is 0.3 to 1.1 % more. The time stayed near 130 ms. These are medians of two times 25 starts of each
  kind, on 2026-12-27, with two stores of the same content.
- **Shown by:** "a store that has its own server runs its own `giulia`" and "a server that another version of `giulia` runs gives a warning, and leaves the `giulia` of the store" in
  [CloneErrorTest.jl](../../test/CloneErrorTest.jl), and the version in [CloneTest.jl](../../test/CloneTest.jl). A trial with stores of the commits `e52d627f2` and `655f5f9b4` ran each kind of command with the new `giulia`.

## 279. An executable writes the places of the calls, and the store names them

**The owner** approved on 2026-12-27 that the store names the calls of a fault, and that each file has the sizes of its frames for it. **The form: a proposal** in
[a-fault-in-an-executable-names-its-place.md](../../plan/done/a-fault-in-an-executable-names-its-place.md).

```text
editor: the index 5 is outside, the number of elements is 4
editor: made from program 12 of main; calls 512:1a 77:3f 3:120
```

- **The file has numbers, and the store has the names.** `giulia explain-fault editor < errors.txt` gives the method and the expression of each call, as `test` does. So a file has no names of its functions, and a person who sends the two lines sends nothing of the source.
- **The size of each frame is in the file.** Then the run process finds exactly the calls that wait, at each instruction. The first size of a function lies in unused bits of its entry in the list of the blocks. Each other size needs one or two bytes.
- **The compile makes the sizes.** The store keeps them between the code of a block and its table, so a build only copies them. **Rejected:** to make them at each build from the tables. A build of the compiler without an edit then needed 5.7 % more instructions, and now it needs 0.6 % more.
- **Rejected: all rows of the table for a function with more than one size.** The first form had them. More than half of the functions of the compiler have a second size, because LLVM puts a small function for a fault behind them. So this form needed 16.9 bytes for each function of the compiler, and the chosen form needs 1.8. For the 107,007 functions of the whole editor, that is 1.8 MB against 0.18 MB.
- **Rejected: a scan of the stack without the sizes.** Many words of the stack look like a place in the code and are old. An old one often leads to a true one, so the store can not find the last calls with certainty, and the line would be long.
- **Rejected: the whole table of the calls in each file.** It has about 96 bytes for each 1,000 bytes of code, and the names come on top.
- **No name for other code.** The command compares the code in the file with that of the store. So a file of another store or of another version of Giulia gets an error and no wrong name.
- **A `catch` pays almost nothing.** A program can throw often. So a throw that a `catch` takes keeps the first four words of the stack and makes no list, which costs 11 instructions of 615. When the `catch` throws again and the run ends, the line has the first call, and the second one when the first frame is small. Then come the calls from the function with the `catch` on.
- **Why four words.** The limit of the owner for such a throw is 2 %. Each word costs 2 instructions, and each word more can hold one more call. Six words gave two calls in the test, but a copy with reads of 16 bytes needed 10 to 14 % more cycles, because the code wrote these words just before. Five words, read one by one, cost 2.1 % and 2.2 % in two of four rows. Four words cost at most 1.9 %, and they always hold the place of the fault itself.
- **A `finally` loses nothing.** The lowest bit of the address of the handler before it marks the handler of a `finally`. A throw makes the complete list when no `catch` waits. The main loop of an editor often lies in a `finally`, and the place alone does not help
  there: it is often in a general function such as `getindex`.
- **Shown by:** [FaultPlaceTest.jl](../../test/FaultPlaceTest.jl), and the random comparison `executables` ([ExecutableComparison.jl](../../test/ExecutableComparison.jl)): each fault of a random program has the calls that a test of the same call has. Both also compare each size of a frame with the tables of the store at each byte of the code (`compare_frame_sizes` in [CallTableUse.jl](../../test/CallTableUse.jl)).

## 280. The run process does not repeat work for an open value

**Built** ([Machine.c](../../runtime/Machine.c), [MadeType.h](../../runtime/MadeType.h)). **The owner** approved the build on a branch on 2026-12-27, after a measure of the start of the whole editor. **The way: a proposal.** A program such
as that editor keeps many values of open types, and the run process found the same facts again and again. Three parts of it now keep or leave out what they do not need again.

- **A walk over a long tuple continues where the last one stopped.** The parts of a tuple of an open type have different sizes, so the process finds part 20 with a walk over the 19 parts before it. A loop over all parts was a walk from the
  first part for each one. `walk_to_part` keeps the end of its last walk with more than 4 parts. A search moves and frees values, so it forgets this walk, and so does the start of a run.
- **A selection keeps no list of the types that it read when no type can change.** The list says when a kept selection is no longer true, which happens only when a program gets another version. An executable, a test, a call and a profile
  have one version from the start to the end. A type that a run makes can go away again, but then the run ends, and no `catch` takes this end.
- **The address of a text finds its symbol.** Most symbols are constants of the code, so the same text comes from the same address each time. A table of 1,024 places keeps the last symbol for each address. Another text can come to the same
  address later, so the process compares the content, and only another content needs the hash.
- **What it gives,** in instructions in user mode, measured on 2026-12-27 with a program for each part. The numbers are the same for the processor of the machine and for each x86-64 processor, to 1 %.

  | One round | Before | After |
  | --- | --- | --- |
  | 6 searches for a symbol in an open tuple of 80 symbols, each one a loop to the place of the symbol | 541,694 | 63,226 |
  | 1,600 calls that select one of 16 methods such as `weigh(value::Held{<:Group0}, other::Group1)` by the types of two open values | 1,348,400 | 1,118,805 |
  | one symbol of 32 names, and one `===` with a symbol | 417 | 150 |

  In the exact measures, a round of `DictionaryCopies` needs 3.1 % fewer instructions. An edit of 100 definitions by code in an instance needs 0.04 % more, in five runs of each side, and
  the cause is not measured. No other program and no other request needs more than the spread from run to run.
- **Rejected: a table with the place of each part in a tuple.** It makes each such tuple larger, also those that no loop reads.
- **Rejected: a kept symbol without the look at the content.** A text that a run makes and frees leaves its address to another text.
- **Cost:** a process of an instance and a process of a small program have 4 kB more memory, because the table of the symbols has 8 kB and a process uses only some of its pages. A file of an executable gets 4 kB more when its code
  comes over the end of a page.
- **Shown by:** "a walk over a long tuple continues where the last one stopped" in [OpenTupleTest.jl](../../test/OpenTupleTest.jl), also with a search at each allocation that moves all values, and the run of `run_refused` in
  [MadeTypeDescriptionTest.jl](../../test/MadeTypeDescriptionTest.jl).

## 281. A place calls a method of `convert` for a value that does not fit

**Built** ([PlacedValue.gl](../../compiler/PlacedValue.gl), [LanguageMethod.gl](../../compiler/LanguageMethod.gl), [TypeMatch.gl](../../compiler/TypeMatch.gl)). **The owner** approved the work on 2026-12-27, and decided that an own
method of `convert` follows Julia completely. The points below are proposals of the assistant. [language.md](../package/compiler/language.md#an-own-method-of-convert) has the rules, and
[library.md](../package/library/library.md#the-methods-of-convert) has the methods of the library.

- **The check puts the call around the value.** `disc.radius = 1` becomes `disc.radius = %placed(Radius, 1)`. So the effects, the exceptions, the record of a test, the methods of an executable and the callers see an ordinary call. Each pass
  of the check takes the call away and decides again, because the type of the value can grow.
- **`convert(T, value)` of the language is a listed method.** The selection chooses between it and the methods of the program and of the library, as for each other function. A second listed method stands for the method of Julia for a value that has
  the type. It makes a call ambiguous where Julia does.
- **A place that only the run finds asks the code.** The run process writes nothing, and it names the type of the place. The code calls `%placed` with this type and the value, and asks the run process again with the result.
- **A part of a tuple goes the same way.** In `disc.radius, count = 1, 2`, the tree has no node for the value of the first part, so the check has no place for its call. The code asks the run process, and calls `%placed` when it names the type.
- **Of a union, only the types that do not fit the place count.** When no method takes one of them, the place has no call, and the run throws. So a `Vector{Int}` takes a value of the type `Union{Nothing,Vector{Int}}`.
- **Rejected: a call from the run process to the code of the program.** The walk of the calls that wait goes from code to code, so it can not pass a function of the run process in the middle. A stop, an exception and a search for free memory
  would then see a wrong chain of calls.
- **Rejected: the code writer adds the call.** About ten places write a value, and each analysis of the compiler would have to learn the hidden call.
- **Cost:** a program whose places have exact types gets no code from it: the file of each small program has the same size with and without it. The file of `DictionaryCopies` gets 33 kB more (6.7 %), because its general code
  `Dict{K,V}(table)` has places whose types only the run knows. The source of the compiler is 1.3 % longer. So the compiler as a file needs 1.4 % more instructions for its own source, and 4.8 % more memory.
  Together with the constants that have a computed value and the errors behind a call that the run selects, which land with it, the file of `DictionaryCopies` gets 46 kB more (9.4 %), and the compiler as a file
  needs 1.6 % more instructions and 8.6 % more memory.
- **Shown by:** [ConvertPlaceTest.jl](../../test/ConvertPlaceTest.jl) for each kind of place, [ConvertTest.jl](../../test/ConvertTest.jl) for the written call and for the order of the methods, and
  [ConvertLibraryTest.jl](../../test/ConvertLibraryTest.jl) and [ConvertedPartTest.jl](../../test/ConvertedPartTest.jl) for the methods of the library. All four compare with stock Julia.

## 282. A search fetches the next values before it follows them

**Built** (`take_work` in [Machine.c](../../runtime/Machine.c)). **The owner** agreed on 2026-12-27 that this change of the search comes first, after
[a measurement with the whole editor](../../plan/pending/a-task-has-a-memory-of-its-own.md#104-the-results). **The form: a proposal.** When a search follows a value, it needs the bytes of this value, and in a large program they are mostly not in the cache
of the processor. The processor then waits for the memory. So the search holds the next 32 values of its work, and the processor fetches the first 128 bytes of each one. The search follows the value that waited for the longest time, and its bytes are then in the cache.

- **What it gives,** for the first check of the whole ProjecturEd, about 22,050 definitions, into a new store with one process. Both sides ran at the same time, each on a processor of its own, and then again with the processors exchanged. The computer had much other work, and
  its processors ran at about 2.2 GHz in place of up to 5.2 GHz. So the seconds are longer than on a quiet computer, and the last column is the result:

  | | Before | After | Less |
  | --- | --- | --- | --- |
  | the marks | 44.0 s and 44.2 s | 17.8 s and 17.8 s | 60 % |
  | all 124 searches | 67.5 s and 67.2 s | 40.5 s and 40.2 s | 40 % |
  | the longest search | 0.88 s and 0.93 s | 0.49 s and 0.57 s | 39 to 44 % |
  | the check | 191 s and 176 s | 167 s and 145 s | 13 and 17 % |
  | the largest memory of the process | 2.24 GB | 2.26 GB | |

  At a low clock, a wait for the memory costs fewer steps of the processor, so the gain at the full clock can be larger. This is not measured with a pair. Two runs before the clock fell, one after the other, needed 102 s and 85 s, which is 16 % less.

  The instructions become fewer too, by 0.9 % for a `load` of 10,000 functions and for the compiler that compiles its source.
- **Why a value waits after its mark:** an array with a million values puts all of them into the work at once. With a wait before the mark, the fetch comes too early for them, and their bytes leave the cache again before the search follows them. With 4 million values that
  an array names in a random order, that form needed 225 ms, as long as the search without a fetch, and a form with the wait after the mark 40 ms. The marks need no fetch: they are 1/64 of the memory, and mostly in the cache.
- **Why 32 values and 128 bytes:** the marks at the largest search of the editor, 0.85 GB in 5.98 million values, were 1.9 to 2.0 times as fast as without a fetch with 16 values and 64 bytes, 2.4 times with 16 and 128, 2.6 times with 32 and 128, and 2.8 times with 32 and 192.
  A value of the editor has 143 bytes on average. The last step gives little, and it reads more memory for a program with small values.
- **Why a value takes the place of the oldest one:** the usual way through the loop then has no count and no test for a full list. A list with a count of both ends needed 36 instructions more for each value, and the exact measures of a `load` and of the compiler became up to 3.3 % worse.
  The search also looks up the description of a value one time now, and not a second time for its size.
- **The result of a search does not change.** The order in which it follows the values is another one, but it marks the same values. The values that move get the same addresses, because the moves walk over the pages.
- **Rejected:** a wait before the mark, and a wait before and after it, which was not faster than the wait after it alone.
- **Cost:** values that lie in memory in the order of the search come early enough without a fetch, because the processor sees the order by itself. The marks of 4 million such values took 27 % more time for a full binary tree, 8 % more for a random tree, 10 % more for a chain, and
  about the same for an array.
- **Shown by:** the tests of the search in [LanguageTest.jl](../../test/LanguageTest.jl) and [BuildTest.jl](../../test/BuildTest.jl), and the test files that search at each new value and check the memory after each call. The store of the whole editor had the same 448,786 states with and without the change.

## 283. The run process gives the exact type of a tuple when the code asks for it

**Built** ([MadeType.h](../../runtime/MadeType.h), [MadeType.gl](../../compiler/MadeType.gl)). **The owner** approved the build on a branch on 2026-12-27, for `typeof` of a tuple that only the run knows and for a type parameter whose
value is such a tuple. The points below are proposals of the assistant. A tuple in the place of an open type holds the type of each part, and no number of its own type
([decision 151](#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts)). [language.md](../package/compiler/language.md#tuples) has the rules.

- **Only a question makes the type:** a `typeof`, a general code that uses its type parameter as a type, and a `FieldError`. A call that only passes the tuple makes no type, so a program with 10,000 lists of types keeps no row for them.
- **The selection marks the list of the types.** It sets the lowest bit of the address when a type parameter stands for such a tuple. A general code that uses a type parameter as a type tests this bit at its start. With the bit, it gives the
  values of the call to the run process, and gets the list with the exact types. So a closure, a method with keywords and `new{T}` need no change, because they read this list.
- **Equal lists have one address,** so a use of `T` compares the address in place of the 8 types.
- **The question has a cost that only the run knows,** so a `typeof` of a value that can be such a tuple makes the fact `exact_types` a no. A tuple with a part of an open type goes into a box for the question, so its `typeof` also makes
  the fact `!makes` a no.
- **A run whose program can change makes no such type** ([decision 188](#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows)). There, `typeof` gives the types that the text of the program names, and
  ends the run for another one.
- **What it costs,** in instructions in user mode, measured on 2026-12-27:

  | One call with a value of an open type | Before | A number | `(1, 2)` | 8 numbers in a tuple | `(left = 1, right = 2)` |
  | --- | --- | --- | --- | --- | --- |
  | `pass(value)`, whose method has a type parameter and does not use it as a type | 202 | 202 | 202 | 202 | 202 |
  | `make_box(value)`, which is `Box{T}(value)` | 790 | 689 | 2,245 | 5,293 | 3,162 |
  | `make_two(value)`, which is `Box{T}(Box{T}(value).value)` | 1,486 | 1,246 | 3,956 | 9,987 | 5,384 |
  | `typeof(value) === Int` | 0 to 11 | 11 | 996 | 2,856 | 1,567 |

  The column "Before" is the call with a number, because each call with a tuple ended the run, except for `pass`. Each number holds about 10 instructions of the loop of the measure. In the last row, LLVM could take the
  whole loop away before, and now it can not, because the loop has a call for a tuple.
- **Rejected: the type in the list of each selection.** The selection knows only the number of `Tuple`, and one list for each tuple type would keep memory for a call that only passes the tuple.
- **Rejected: a second code for each method, which only a call with a tuple enters.** Each general code gets one more function, and the test needs only a few instructions beside the selection.
- **Rejected: the number of the exact type in front of each tuple.** Each tuple that goes to an open place would pay for the search, also when nobody asks for its type.
- **Not in the language yet:** the type of a tuple with a `Val` whose value only the run knows. The run ends there, and no `catch` takes this end.
- **Shown by:** [TupleTypeTest.jl](../../test/TupleTypeTest.jl), which compares each form with stock Julia, and "an executable gives the exact type of a tuple that only the run knows" in
  [ExecutableSlotsTest.jl](../../test/ExecutableSlotsTest.jl).

## 284. The methods that can fit a call are an answer of the store

**Built** ([Selection.gl](../../compiler/Selection.gl)). **The owner** approved the search for the cause of the slow build of the whole editor and its repair on a branch on 2026-12-27. The points below are proposals of the assistant. A call with a value of an
open type, such as `measure(value)` with `value::Any`, needs the methods of `measure` that can fit it. The check of a body asks for them in many places, and each time the compiler compared the types of the call with each method of
`measure`. The whole editor has 508 methods of `print_document` and about 1,100 own methods of `getproperty`, so this was 53 % of its first check. Now the list is the answer of the question `ASK_POSSIBLE_METHODS`, whose name is the slot of the call.

- **The question reads all methods, and a body reads only the list.** After a new method of `measure`, the compiler makes the lists for the calls of `measure` again. A body whose list stays equal keeps its answer.
- **The store keeps the list,** and not only the memory, as for `ASK_POSSIBLE_SLOTS`. The answers about the bodies read it, so their records need it, and the next holder does not compare the types again.
- **The names of the types come first.** The search compares a call with each method of its function, and a check compares each general method with each other one. This work grows with the square of the
  count of the methods: a library with 9 % more definitions, and with 50 methods of `iterate` in place of 37, made the search 41 % slower. For most pairs, the names of
  the types say that no value fits both (`has_apart_type`, [decision 112](#112-a-call-that-can-stop-the-run-for-two-methods-without-a-winner-gets-a-warning)), and then the search reads no signature and compares no types. An array has the names `Vector`,
  `Array` and `AbstractArray`, each tuple `Tuple` or `NamedTuple`, and each function and closure `Function`. An open type of the call has the names of its limit, and at a place
  of the type `Any` the search asks for no names, so an edit of a struct makes no such list again. The load of this library needs
  17.4 G instructions in place of 19.6 G, and all its answers are equal.
- **The search for the callers of a function goes through the lists.** A body that only reads the list for its call is no reader of `ASK_METHODS`. So `list_name_questions!` also gives the lists of a name, and those that read another list, as the list for a
  call with keywords does. Without this, the function with the call `draw(value; size = 2)` was no caller of `draw`.
- **What it gives,** for a text of the editor with 22,401 definitions: the first check needs 862 G instructions in place of 1,456 G. An edit that adds a method of `print_document` needs 4.5 G in place of 12.6 G. All 570,744 answers that both checks have are equal.
- **Cost:** 22,243 more answers in the store of this program, and 4 % more memory in the first check. The store is 1 % smaller, because a body reads one list in place of all methods.
- **Rejected: a table of the lists in the memory of the process.** It makes the first check as fast. But no record says which list a body used, so an edit does not know which bodies it must check again.
- **Shown by:** "an edit makes a list of the methods that can fit a call again only when it can change the list" and "the search for the callers of a function goes through the lists of the methods that can fit a call" in
  [QuestionTest.jl](../../test/QuestionTest.jl), "a question reads no signature of a method for another struct", "the possible methods follow the names of types" and "the search leaves
  out only methods that can not fit", which compares about 80 types with each other, in [QuestionTest.gl](../../test/QuestionTest.gl), and the random edits of the comparisons `questions` and `properties`.

## 285. The array and the variable whose values have two types

**Built** ([ArrayType.gl](../../compiler/ArrayType.gl), [JoinedType.h](../../runtime/JoinedType.h), [PromotedType.h](../../runtime/PromotedType.h)). **The owner** decided on 2026-12-26 that a list of values with two types gets the type of
Julia, without a warning (P9 of [the plan](../../plan/pending/the-language-takes-more-code-of-julia-as-it-is.md)), and approved the build on 2026-12-28. The points below are proposals of the assistant.
[language.md](../package/compiler/language.md#an-array-without-a-written-type) has the rule.

- **The compiler finds the type when it knows the types of the values, and the run process finds the others.** Both have the rule of Julia: `promote_type` from the first value to the last one, with `typejoin` for two types without an own rule.
  `Nothing` and `Missing` stay beside the type of the other values.
- **A value then goes to a place of this type,** as in `Shape[a, b]`. The check puts the call of `convert` around it, and the code of a run asks the run process again with the value that the method gives
  ([decision 281](#281-a-place-calls-a-method-of-convert-for-a-value-that-does-not-fit)). Only one of two arrays or one of two pairs can need this, so each other array has no code for it.
- **The checker gets a type above each type of the run.** Two values of the type `Box{<:Shape}` give an array whose elements have the type `Box`, and not `Box{<:Shape}`, because Julia joins no parts in braces.
- **`Pair` comes from the method of `=>`.** The run process makes the type `Pair{Symbol,Any}` from the forms of the name `Pair`, and the code gives it this name. A program without the library has no pairs, so its code names none.
- **A type that the language does not have is an error.** Julia gives `NamedTuple{(:a,)}` for two tuples with the same names. The error names the form `Any[...]`.
- **Rejected: a union of the types of the values,** such as `Union{Circle,Square}`. A `push!` of a third shape works in Julia and would fail here.
- **Shown by:** [ArrayTypeTest.jl](../../test/ArrayTypeTest.jl). Random groups of two and three values, with known and with open types, have the type and the elements of stock Julia. A call with the array selects the method of Julia, so the
  type of the checker is above that of the run.

### The variable

**Built** (`place_variable_value!` in [Checker.gl](../../compiler/Checker.gl)). **The owner** decided on 2026-12-26 that `limit = 1` and then `limit = "none"` stays an error, and that this error names the form `limit::Any = 1` (P8 of
[the plan](../../plan/pending/the-language-takes-more-code-of-julia-as-it-is.md)), and approved the build on 2026-12-28. The points below are proposals of the assistant.
[language.md](../package/compiler/language.md#the-type-of-a-variable) has the rule.

- **The variable is a place with a type,** as a field is. The check puts the call of `convert` around a value that a method changes, a number changes in the code of the assignment, and the run process changes a value of an open type.
  In a general code whose type names a type parameter, the run process gets the type and changes the value, as at a `return`.
- **The type stands at the first value in the text.** Julia takes the type at each assignment of the variable, but it takes only one. With one place, a reader of the text finds the type where the variable begins.
- **The tree keeps the type as the third child of the assignment.** The variable stays the target, so each search for the variables of a function finds it as before. The type is a node of its own, so a new name of a struct reaches it.
- **A shared variable has its type in the code of the closure too.** The assignment that takes the box out of the closure names the type again.
- **The error names the nearest type above both,** such as `shape::Shape` for a `Circle` and a `Square`, by the rule of the array. An argument and the variable of a `for`
  have no first value in the text, so the error there asks for another name.
- **A type with `Nothing` joins with a type that it contains.** The compiler takes `Nothing` away from both types, joins the others, and adds `Nothing` again. Before, `[first]` with an element of an open type and then a
  `Union{Nothing,Vector{Int}}` was an error (fault 259).
- **Rejected: a type for a variable of the instance.** In Julia, a global with a type changes each later value. Here each request gives such a variable a new type, so a written type would promise what the next request does not keep.
- **Shown by:** [VariableTypeTest.jl](../../test/VariableTypeTest.jl). Random programs with 24 types and 22 values, in ten forms such as a branch, a loop and a closure, give the results and the exceptions of stock Julia.

## 286. `String(bytes)` empties the array, and an `IOBuffer` knows the place of its next byte

**Built** ([Checker.gl](../../compiler/Checker.gl), [LanguageText.gl](../../compiler/LanguageText.gl), [Reader.gl](../../compiler/Reader.gl), [OpenOperation.h](../../runtime/OpenOperation.h), [library/stream.gl](../../library/library/stream.gl),
[library/write.gl](../../library/library/write.gl)). **The owner** asked on 2026-12-28 for these functions with the results of Julia, so that ProjecturEd needs no other form of them. **The form: a proposal.**
[language.md](../package/compiler/language.md#an-output) and [library.md](../package/library/library.md#the-reads-of-a-buffer) have the rules for a program.

- **The problem:** the language had only `String(copy(bytes))` and `IOBuffer()`. A buffer took a text, a byte or an array of bytes, one in a call, and no function could read it. The converter of ProjecturEd wrote other code for each such call.
- **`String(bytes)` is a change of the array.** It counts as one for the restrictions, for the conditions of a struct and for the length that a loop knows, as `push!` does. An array with an open type gets the same change in the run process.
- **One place is for the reads and the writes,** as in Julia. The field `place` is 0 while a buffer that takes writes stands at its end. Then the field `tail` is the array `data` of all bytes. After a
  `seek`, and in a buffer that takes no write, `tail` is an empty array without room.
- **The write of one byte tests only the room of `tail`,** and each `push!` needs this test too. So it costs the same as a `push!`. A write of a text tests `place`, which is 2 instructions of 54.
- **A write into a buffer has no check at its start.** A function that calls another one has a check there, for a stop and for free memory, so that each recursion reaches one. A write calls another function only in the rare
  case, and that function never calls the write again. The check needed 5 instructions in each copy of the write of a byte.
- **Rejected:** the field `ptr` with the numbers of Julia. Each write then tested two fields and moved `ptr`.
- **`IOBuffer(text)` and `IOBuffer(bytes)` are methods of the language.** So a call with a value of an open type selects one of them in the run, or a method of the library, such as the one for a `SubString`.
- **The reads are in the library.** Those that a file and a program share are now for `Union{InputStream,IOBuffer}`, and a buffer has its own method of the three functions that take the bytes.
- **A program can add a method of `write` for each call that the language does not compute.** Before, its first value had to be a text. The library uses this for a character, a symbol, a number and several values, for each type below `IO`.
- **`round(x; sigdigits)` counts the digits as Julia does,** also for a float just below a power of 10, where the logarithm of Julia rounds up. The language has no logarithm. So the compiler keeps, for each
  power of 10, how many floats below it the logarithm of Julia first gives the power: 1,264 characters for a `Float64` and 168 for a `Float32`. A test computes both texts with stock Julia.
- **Rejected:** a computation of the logarithm from the distance to the power. It was one float wrong at 171 of the 616 powers of a normal `Float64`.
- **Rejected:** an own type of the library for a buffer that a program reads. `print`, `show` and `IOContext` know the `IOBuffer` of the language, and the name must be the one of Julia.
- **Rejected:** the writes of other values in the language. They are 60 lines of the library, and each one is made from the write of bytes.
- **Cost:** in instructions for each call, before and after: 11.5 and 11.7 for `write(io, byte)`, 52 and 54 for `write(io, text)`, and 292 and 294 for `print(io, number, ", ")`. The time is the same. The run
  process is 5 kB larger, and so is each executable. A buffer needs 24 bytes more.
- **Shown by:** [ByteTextTest.jl](../../test/ByteTextTest.jl), [ByteBufferTest.jl](../../test/ByteBufferTest.jl), [NumberKeywordTest.jl](../../test/NumberKeywordTest.jl) and [NumberTextTest.jl](../../test/NumberTextTest.jl), which compare each rule with stock Julia.

## 287. The call of a value with keywords gives them as one tuple with names

**Built** in step 10 of [the plan](../../plan/pending/the-language-takes-more-code-of-julia-as-it-is.md). **The owner** agreed on 2026-12-28 that the language takes keywords in the call of a value and in a closure, in place of a form of the converter. **The form: a proposal.**

```julia
function paint(draw::Function, x)
    return draw(x; size = 2)
end
paint((x; size, name = "box") -> string(name, " ", x, " ", size), 1)
```

- **When the compiler knows the function,** the call is the call by the name, or the call of the code of the closure. It has the same code and the same time.
- **When only the run knows it,** the call makes one tuple with names of its keywords, `(size = 2,)`. The description of the type of the function has one entry for all these calls, `called draw(Vararg{Any}; ...::NamedTuple)`, with the mark `CALL_WITH_NAMES` in the place of
  the count of values ([decision 142](#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)). The entry makes a tuple of the values and goes the way of `draw(values...; options...)`. So the choice of the method, the default values and the exceptions are those of a call by the name.
- **Only a function with a keyword has the entry.** For each other one, the run throws the `MethodError` of Julia, which names the keywords and their types.
- **A closure has a code for each set of keywords** that a known call gives, `Closure {1, f(Int)}(Any; size::Int)`, beside its codes for the values that a call leaves out. A keyword has its written type there. The code gives each other keyword its default value before the block of the closure, in the order
  of the text. For the entry, the code `Closure {1, f(Int)}(Any; ...::NamedTuple)` looks for each keyword of the closure in the tuple.
- **`options...` as the last keyword of a closure** has the rules of a method: the block gives it to a call, or counts it with `length(options)`.
- **The fields of a closure with keywords are those of Julia,** without the name of the first one. Julia puts the block into a second function, which is the first field and has the variables of the block. So the other fields are the variables that a default value uses.
  The name of the second function has a number that Julia counts, so `fieldnames` ends the run, and `fieldcount`, `hasfield` and a read of another field give what Julia gives.
- **Why:** a caller does not know the names of the keywords of an open function, so an entry for each set of names has no end. One tuple needs one entry, and its type already carries the names and the types of the values.
- **Rejected:** a function of its own for each closure with keywords, which the converter writes. It changes the text of the program, and it can not help a call whose function only the run knows.
- **A later possibility:** an entry of its own for each set of names that the calls of the program give. Such a call would need no tuple, but a new set of names in one call changes the description of each function with keywords.
- **Cost:** a call without keywords runs the same instructions as before, 65 for a small function that only the run knows, and 86 for one with keywords. A call with one keyword runs about 3,700 instructions, or 0.6 µs, and with two about 4,000. A call by the name with a list of keywords takes about two
  thirds of this time. In an executable whose code has a call with keywords of a function that only the run knows, each function with keywords that is a value adds about 2.6 kB, and the first one adds 47 kB, the code for lists of keywords. An executable without such a call has no entry for it
  ([which methods an executable has](../package/runtime/executable.md)). The run process has 1.3 kB more code, which makes each file one or two pages of 4 kB larger.
- **Shown by:** [KeywordValueTest.jl](../../test/KeywordValueTest.jl), "an edit of a closure with keywords reaches the calls of the closure" in [ListCallServerTest.jl](../../test/ListCallServerTest.jl), "an executable has the code for calls with keywords of a function that is a value only when its program has such a call" in
  [ExecutableSlotsTest.jl](../../test/ExecutableSlotsTest.jl), and the random comparison `keyword-lists`.

## 288. An empty list from a rule has the type that the compiler knows

`[x + 0.5 for x in items]` is a list from a rule. When it has an element, its type comes from the elements, as in Julia. When it has none, Julia takes the type that its own type analysis finds for the element. **The user** decided on 2026-12-28 that
Giulia takes the type that its compiler knows. So the two can differ:

| The list, with `items = Any[]` | Julia | Giulia |
| --- | --- | --- |
| `[x + 0.5 for x in items]` | `Vector{Any}` | `Vector{Float64}` |
| `[string(x) for x in items]` | `Vector{Any}` | `Vector{String}` |
| `[x for x in items for y in 1:2 if x isa Int]` | `Vector{Any}` | `Vector{Int}` |
| `[x for x in items]`, `[(x, 1) for x in items]`, `[x for x in items if x isa Int]` | the same type in both | |

- **The reason, from the assistant.** The type of Julia comes from its type analysis, which can change with each version of Julia. Giulia would need a copy of this analysis, with the methods and the rules of Julia.
- **A program that needs one type writes it:** `Any[x + 0.5 for x in items]`.
- **A test compares the lists with an element with stock Julia,** and the empty lists with a table of the types of Giulia ([ListRuleTest.jl](../../test/ListRuleTest.jl)).

**Rejected:** `Vector{Any}` for each empty list of an open type. It is not the type of Julia for `[(x, 1) for x in items]`.

## 290. The store does not depend on the order of the work

**Built** ([StateOrder.gl](../../server/StateOrder.gl)). **The owner** agreed on 2026-12-27 that this step of [the check on many processors](../../plan/pending/the-processors-share-the-answers-of-a-check.md#43-threads-after-the-new-order-of-the-memory) comes first. **The form: a proposal.**
When many threads check a program, the answers come in another order each time. The store must be the same each time, because the numbers in it choose the numbers of the slots and the bytes of the code file.

- **The rule:** a check writes its states in the order of a walk. The walk starts at the questions that the store must have, in the order of the numbers of their names in the store. The names without a number come after these, in the order of their hashes. From each question the walk goes to all that it reads, in the order of the records. These orders come from the program and the store alone.
- **Three kinds of questions must be in the store:** each one that the request asked, each input with a text, and each one that has a state in the store before the edit. Without a new state for the last kind, the next request would read the answer from before the edit.
- **An answer that nobody reads gets no state.** A computation that stops at a missing answer can ask a question that its last run does not ask. Which questions these are depends on the order of the work. In a program of about 5,500 functions, 17 and 29 of 122,800 states differed for this reason
  in two mixed orders. The next request that needs such an answer computes it.
- **The memory of a holder keeps an answer without a state,** and the question keeps its mark. When a record of a later write names the question, it gets its state. Without this state, a new process would not see that a change reaches the reader through this question, and it would keep an old answer.
- **In a circle, `ask` gives no answer of a chain after the first missing one.** A computation of a circle goes on after this place, and `ask_each` then names more questions, such as the summaries of all methods that a method calls. The answer of the circle does not use them. But the order of the work decides which of them
  are known, and the record of the circle named the known ones with their answers.
- **The order in which the request asks has no effect.** After an edit, the server asks for the callers of a function in the order of a list of readers, and this list comes from the order of the work. The numbers of the names can not give the order either, because a name that the compiler makes gets its number
  in the order of the work.
- **The records of a build have an order of their own.** A build writes no states ([decision 292](#292-a-build-keeps-its-answers-as-records)). It walks from the questions that it asked, and writes the new records that it finds in the order of the names. An answer that comes from a record of the store gets a mark for this (`MARK_RECORDED`). So a build without an edit sorts and writes nothing. A check that needs a question with this mark later still writes its state.
- **An edit does no work for an answer that it does not change.** A question gets a mark when it gets a new answer, and only a question with a mark counts as asked. An edit whose test reaches 10,000 functions asks 40,000 questions, and 14 of them have a new answer.
- **Rejected:** a sort of all states by their names. It needs the texts of all names, and the walk needs only the records.
- **Shown by:** the random comparison `work-orders` ([WorkOrderComparison.jl](../../test/WorkOrderComparison.jl)). The variable `GIULIA_ORDER_SEED` mixes the order in which a request finds its answers, and the list of the new answers before a write. After each command, the
  comparison also looks for a state whose record reads a question without a state.

## 291. The time limit of a run ends it at a check

**Built** (`note_time_limit` in [Call.c](../../runtime/Call.c), `arrive_at_check` in [Machine.c](../../runtime/Machine.c)). **The owner** chose this way on 2026-12-28. **The form: a proposal.** The signal of the time limit came at any instruction and ended the run there. Now it only sets a mark, and the
run ends at its next [check](../package/compiler/machine-code.md#the-checks), the place where Ctrl-C stops a run too ([decision 59](#59-a-thread-stops-at-a-check)).

- **Why:** an instance without a backup continues after a run that ended. When the signal came in the middle of `malloc`, the lists of the free memory of the process stayed half changed. The same is true for the table of the symbols and for each other list of the run process. A later request then ended the
  instance with all its variables.
- **What was before:** the signal waited during three kinds of work: a search, the exchange of a question, and a line of the answer. Each other function of the run process needed the same words, and nothing found a place that forgot them.
- **The differences from Ctrl-C:** no `catch` takes the end at the limit, and no `finally` runs.
- **The signal comes again** after each millisecond of processor time, because a check can lose the mark ([tasks.md](../package/runtime/tasks.md#the-stop-by-a-person)).
- **A C function without an end never comes to a check.** So the signal ends such a run itself, after one more second of processor time. What the C function did then stays half done, as before. A search can need more than a second, and it always ends, so the signal does not end a run in one.
- **Rejected:** the signal waits in each function of the run process that asks for memory. A new function could forget it, and the code of a program calls C functions too. **Rejected:** the instance ends after a run that came to its limit. A person who works without a backup loses all variables then.
- **Cost:** no exact measure changes by more than its own variation, and the small run process has the same size to 50 bytes. A request with a limit of 50 ms, whose loop makes texts or calls functions, ends after 50.8 ms in the median, as before, and at most 4 ms later. An endless loop with an almost empty body ends
  after 52 to 53 ms in the median and after 60 ms at most, against 51 ms before. Such a loop does little more than its check, so it loses the mark often, and the next signal brings it back. These are 82 requests of each kind on each side.
- **Shown by:** [InstanceTest.jl](../../test/InstanceTest.jl). It stops 60 requests in a loop that makes symbols and compares the next request each time. Before the change, the instance ended in this test. It also stops a C function that reads a file without an end.

## 292. A build keeps its answers as records

**Built** ([Build.gl](../../server/Build.gl), [StoreWrite.gl](../../server/StoreWrite.gl)). **The owner** approved the repair on a branch on 2026-12-28. The points below are proposals of the assistant. A build needs answers that the check of a program does not ask for:
the code of each selection for a file (`ASK_DIRECT_CODE`), and the code and the trees of slots that only the compiler makes. The whole editor has about 148,000 of them, and each build made them again, also when nothing changed. Now the build
writes each new answer into the table `records`, with what it read. The next build finds the record and takes its answer when all reads are equal.

- **A record of a build has no state.** So no check has these answers, and `readers` has no row for them. An edit that changes what a selection read does nothing for it, and the next build makes the new code.
- **What it gives,** for the text of the editor with 132,206 functions in the file: a build after a small change needs 8.0 s and 64 G instructions in place of 22.0 s and 228 G. The times of the edits are the same as before.
- **Cost:** 36 MB more in the database of this program, 2.8 %. The first build writes the records in one change of the store.
- **A build with another safety level than the process writes no record.** Its answers read the level as a setting of the request.
- **`collect` deletes these records,** because no state names them. The next build makes them again, one time. The exception is the last build of each file with the compiler
  ([decision 347](#347-a-program-with-the-compiler-has-a-list-of-what-its-code-read)).
- **Rejected: a new check of the same program with the states of these answers,** as for a new version of a library. A build needs 6.7 s then. But the holder of the branch reads the program again after each build, so an edit of a body needs 0.36 s in place of 0.10 s, an edit
  with a new method makes the codes of selections that only a build needs, and the database gets 61 MB more.
- **Shown by:** "a build keeps its answers as records without a state, so the next build makes only those that an edit changed" in [BuildTest.jl](../../test/BuildTest.jl), and the random comparison `builds`.

## 293. A long search uses many threads

**Built** (`follow_with_helpers`, `correct_together` and `run_together` in [Machine.c](../../runtime/Machine.c)). **The owner** ordered on 2026-12-28 that each program uses many threads by default, and that a person can set the number.
**The form: a proposal,** in [section 11 of the plan](../../plan/pending/a-task-has-a-memory-of-its-own.md#11-the-search-on-many-threads). Two steps of a search for free memory took most of its time: the marks, which follow each pointer, and the corrections, which write the new address
of each value that moved. Helper threads now share these two steps with the thread of the program. The other steps stay on one thread. The program itself waits, as before.

- **What it gives,** for the first check of the whole ProjecturEd, about 22,050 definitions, into a new store with one process. The runs came in turns, on 8 processors of a computer with a load of 7 to 11:

  | | 1 thread | the rule of the search |
  | --- | --- | --- |
  | the marks | 8.70 s and 8.36 s | 1.68 s and 1.73 s |
  | the corrections | 8.15 s and 8.02 s | 1.20 s and 1.24 s |
  | the pages that a copy still shares, on one thread | 2.89 s and 2.80 s | 2.90 s and 2.73 s |
  | all 124 searches | 20.6 s and 20.0 s | 6.7 s and 6.6 s |
  | the longest search | 0.251 s and 0.236 s | 0.095 s and 0.077 s |
  | the check | 83.1 s and 78.4 s | 64.3 s and 67.1 s |

- **The result of a search does not change.** The helpers mark the same values, and the moves walk over the pages on one thread. So each value gets the same address with each number of threads. The store of the whole editor had the same 448,786 states in all runs.
- **When it uses helpers:** one thread marks the first 4 MB of values alone, because the start of the helpers costs about as much as this. Most searches of a small program end before that. Then the first long search takes at most 8 threads, and at most as many as the process has processors.
- **Fewer threads when other programs work:** a thread of a step always has work or looks for some, so it waits only for a processor. So the processor time of all threads, divided by the time of the step, is the number of the processors that the process got: 7.9 on 8 free processors, 6.9 when another
  program used one of them, and 1.0 to 1.5 with two threads beside busy programs. The next step has so many threads, rounded, and one more when no thread waited. A search on one thread measures nothing, so after 8 of them, one search tries a helper.
- **A helper lives only during a step.** So a copy of the process never misses a thread, and a program that runs has none. A helper blocks all signals.
- **The number:** the variable `GIULIA_SEARCH_THREADS`, or `--search-threads` of `giulia run`, `giulia start` and `giulia build`, sets the largest number of threads, from 1 to 64. With 1, no search starts a helper. The number is not a part of a stored result, because it changes only the time.
- **The time limit of a run counts the time of the thread of the program,** and not that of the helpers. Before, it counted the process, so 8 threads would use the limit 8 times as fast during a search.
- **With no free processor:** four checks at the same time on 4 processors need 99.7 s and 97.8 s on average, against 102.4 s and 96.3 s with one thread. The single runs differ from 78 to 116 s, because other programs used the same processors. One check beside three programs that always work needs 84.5 s and 83.9 s,
  against 84.8 s and 86.2 s.
- **Rejected, because a measurement showed it:** the count of the threads that run in `/proc/loadavg` as the limit. It is for the whole computer. Four checks that shared 4 of its 32 processors each saw 24 free ones, and became 12 % and 7 % slower than with one thread.
- **Rejected:** only the compiler uses helpers, and another program asks for them. **Rejected:** helpers that wait between two searches, because a copy of the process has only the thread that made it.
- **Cost:** the run process of an executable has 365,280 bytes, 13.5 kB more (3.8 %), and `giulia` 945,736 bytes, 26 kB more (2.8 %). [Decision 171](#171-a-small-build-leaves-out-the-names-for-a-debugger) then takes more away than this: 327,936 and 851,528 bytes. The start of an executable needs 202,315 instructions, 5,000 more, because it looks for three more functions of the C library. One long chain of values needs about two times the time of the marks on one thread, because the threads give the one next value to each other. An array of values in a random order gains almost nothing.
- **Shown by:** [SearchThreadsTest.jl](../../test/SearchThreadsTest.jl), where a program in C makes the same random values with 1, 2, 3 and 8 threads and compares each place after each search. With `GIULIA_CHECK_MEMORY`, each search with helpers marks again on one thread and compares. The comparison
  `memory` runs its random programs also with three threads. The check for data races of the C compiler found nothing in runs with 8 threads.

## 294. A block can have a memory of its own

**Built** ([Arena.gl](../../compiler/Arena.gl), [Arena.h](../../runtime/Arena.h) and [ArenaValue.h](../../runtime/ArenaValue.h)), and the compiler uses it for its own work ([questions.md](../package/compiler/questions.md)). **The owner** approved on 2026-12-28 the design, its differences from the first form, and the build of its seven parts.
**The form: a proposal,** in [section 12 of the plan](../../plan/pending/a-task-has-a-memory-of-its-own.md#12-step-2-in-detail-the-open-arena-on-one-thread). `run_in_arena() do … end` gives the new values of a block pages of their own, an arena. At the end of the block, its result is copied out, and all other pages become free together. No search visits them.

- **A program can not make a wrong reference with it.** Each write of a reference into an older value has a check. When the value would live shorter than its owner, the run process copies a small value that can not change. In each other case, the arena joins the memory of the owner: its pages stay, and a later search frees them. So a block that does not fit the form costs memory, and never gives a wrong result.
- **`make_beside(owner) do … end`** puts new values into the memory of an older value, for example a new row of a table that lives longer than the block. `place_beside(owner, value)` is the short form for one value.
- **Only a program that calls `run_in_arena` has the checks,** and then in each of its functions. The word in a comment or in a text does not count. In each other program, a block is the plain call of its function, and the machine code is the same as without this decision.
- **The first values of a new value have no check.** Inside `make_beside`, a new value lies in an older memory than the values that it gets. The end of the block looks at each new value one time and makes each reference right. Until then, no search covers an arena around the block.
- **Times,** on a computer with other work: 12 ns for an empty block, 25 ns for a block with one value, 3.4 ns for a check that reaches C, and 0.4 to 0.9 µs for the end of a block with 1 GB.
- **`GIULIA_SEARCH_REPORT`** gives the number of the blocks and of the joins, and the bytes that joined. It can not name the place of a write, because an executable has no table of its calls and no names of the functions of the language.
- **Rejected:** a check only in the functions that a block can reach. This list changes with most edits, and each change would give many functions another machine code. **Rejected:** a check at each first value inside `make_beside`, because each function that makes a value would need it, also in C. **Rejected:** two inner functions that only the library can use, because an exception between them leaves the wrong memory in use.
- **Cost:** each executable has the C code of the arenas, also when the program does not use them. This is 24.6 kB in the smallest executable. Without the tables for a walk of the stack ([decision 171](#171-a-small-build-leaves-out-the-names-for-a-debugger)), it has 331,867 bytes, as before the search on many threads and the arenas. Its start needs 0.8 % more instructions. A compile of a small source needs 1.0 % more.
- **What the compiler gains:** each computation of the five kinds of questions with the most garbage runs in an arena. The compiler as an executable compiles its own source with 8.5 % fewer instructions and 24 % less memory. The first check of the whole
  editor needs 24 searches of all memories in place of 124, and gives the same 448,787 states. **The owner** chose on 2026-12-28 half of the limit of the common memory for a request: 49 searches, 1.69 GB in the largest process in place of 2.18 GB, and
  72 s in place of 65 s in one run each. Without arenas, one run needed 72 s and 2.20 GB. A small request gains nothing, so its first 1,000 answers run without an arena.
- **The compiler inside a Julia process has no arenas,** because its memory there has no pages. **The owner** said on 2026-12-28 that this can wait for the bootstrap.
- **Shown by:** [ArenaTest.jl](../../test/ArenaTest.jl), [ArenaReportTest.jl](../../test/ArenaReportTest.jl), and the random programs of the comparison `arenas`, which give the results of stock Julia with 7 settings of the memory. Each other test file can run with an arena around nearly each method of its programs ([ArenaUse.jl](../../test/ArenaUse.jl)). [OpenArenasTest.jl](../../test/OpenArenasTest.jl) does the same in C, where random blocks, writes, joins and searches run
  against a model. The tests found all 18 planted faults of the language and all 37 of the C code.

## 295. The log has one scoped value, which the start of a program gives

**Built** ([log.gl](../../library/library/log.gl)). **The owner** agreed on 2026-12-28 to build the log of Julia in the library, with one global value for the logger of now, and then to the line at the start
of a program, a proposal of the assistant.

Julia keeps the global logger in a variable of the process. Giulia has no such variable ([decision 11](#11-no-global-state-and-no-macros-for-now)). So `LOG_PLACE` is a scoped value, and the start of a program gives it an object that `global_logger` changes:
`with(LOG_PLACE => make_log_place()) do … end`.

- **Why one value is enough:** `with_logger` gives the same scoped value another object, which holds the logger of the call and the place of the global logger. A task that starts in it gets this object too.
- **A test starts with its own place,** so it can not change the logger of another test. In Julia, a test sees the logger that the test before it left.
- **Without the place,** a line goes to `stderr` as in Julia. `global_logger(logger)` and a line with `maxlog` throw an error that names the line to write, because nothing could keep the change. A silent loss of the change was no choice.
- **Not chosen: a scoped value whose first value each run computes for itself.** A program would then need no line at its start, as in Julia. But it changes [decision 48](#48-scoped-values-and-no-other-global-state): each program could keep a state that no argument shows.
- **Rejected: the logger in the environment of the process,** as `ENV` is outside of the program. The environment holds only texts, and a test that logs would need `declares(outside_effect)`.
- **Shown by:** [LogTest.jl](../../test/LogTest.jl), with the texts and the loggers beside stock Julia.

## 296. A call that a run repeats finds its row with numbers

**Built** ([Machine.c](../../runtime/Machine.c)). **The owner** approved the work on a branch on 2026-12-28. The points below are proposals of the assistant. A call with open values, a property and a field by its name ask the table of
selections each time. The search needed 14.8 % of the cycles of three slow sets of the tests of the editor. 77 % of the searches found their row at the first place, so the walk was short: the cost was to read the
descriptions of the types, to make the hash of their addresses and to compare the key in a second array. Now a small table with numbers as keys, the near rows, comes first
([how it works](../package/runtime/runtime.md#the-near-rows)).

- **What it gives:** the three sets need 19.7 % fewer instructions and 15.8 % fewer cycles. The small run process gets 704 bytes larger.
- **All near rows end at each change that can change an answer.** A near row does not know what its answer depends on. Such a change is rare in a run, and the table of selections still has the rows that stay valid.
- **The table of selections is now the rare way,** so its functions have the mark `RARE`, and the C compiler makes them small. Without this, the code of the run process grew over the end of a page, and each executable got 4,096 bytes larger.
- **Rejected: a fixed place for the 1,024 near rows.** Their 32 kB lay between the small variables of the run process, so a program wrote into 8 kB more.
- **Rejected: the key in the row of the table of selections.** It saves the read of the second array, but the hash and the descriptions stay.
- **Rejected: the last row at the place of the call.** It needs other code for each call, so each executable gets larger.
- **Rejected: one counter for the changes of all types.** No search of an executable checks a type, so nothing can go away there.
- **Each key has two places, and a new row moves up to four others** (fault 489). This is a proposal of the assistant. With one place, a loop can have two calls whose rows take it from each other in each round. The numbers of the
  types decide this, and they come from the order in which the program got its types. So one program, `DictionaryCopies`, needed 13 % more instructions in 7 of 26 orders. Now these 7 orders need 1.6 % more than the other 19, which did not change. *Rejected:* the place beside
  the first one as the second one, because three calls then share two places in one of the 26 orders. *Rejected:* to look at both places in the code of each call,
  because each call then pays six instructions. *Rejected:* more moves, because a program with more calls than places pays for them at each new row.
- **Rejected: 2,048 places.** The three sets need 0.4 % fewer instructions, for two times the memory.
- **A program with more than one thread** must give each thread its own near rows, because a row has more than one word.
- **Shown by:** "a row that a process used often ends with the program that gave it" in [NearRowTest.jl](../../test/NearRowTest.jl), for a new method, a deleted method, a merge, another supertype, an own property and
  fields at other places. A second test compares 1,728 calls with stock Julia, more than the near rows have places.
  [SelectionEnds.c](../../test/SelectionEnds.c) compares 200,000 random searches with a model, and asks whether 200 loops with 12 random calls keep all their rows.
- **An end of a run at any instruction leaves the rows in order** (fault 282). The time limit can end C code, and the process of a program goes on. Each write that makes a row or a room valid comes after what it needs. Rejected: to hold the
  time limit for each new row, because that needs two calls of the system. Shown by "a run that ends at any instruction leaves the rows in order" in the same file.

## 297. A sample of the memory is the value that goes over a place in the count of the taken bytes

**Built** in step 3 of [the plan of the profile](../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md) ([Machine.c](../../runtime/Machine.c), [Samples.c](../../runtime/Samples.c), [ProfileRun.c](../../runtime/ProfileRun.c)).
**The owner** chose that a profile shows the time and the memory, on 2026-12-23. The points below are proposals of the assistant. `giulia profile <branch> <function> --memory` names the methods that make the values of a run, with their share of the bytes
([profile.md](../package/runtime/profile.md#how-a-sample-of-the-memory-works)).

- **The machine ends the room of the code at the next sample place.** So the code calls the machine there, as at the end of a page, and the program has the same code with and without a profile. A run without a profile pays one test when a page is full.
- **The distance between two places changes, with the same numbers in each run.** **Rejected: a sample for each page of 64 KB, as the plan said.** A loop whose rounds take a part of a page gives the same value at the end of each page, and the
  profile then says that this value takes all memory. **Rejected: random numbers of the system,** because two runs then differ.
- **A run with less than 1,000 samples runs one more time with a smaller step,** and with a sample for each value when it takes at most 4 MB. **Rejected: runs until there are 1,000 samples, as for the time.** Each run takes the same values, so more runs
  with one step give no new fact. **Rejected: always a sample for each value,** because a walk for each value makes a run with millions of values too slow.
- **The answer has `taken_bytes` of one run,** which the machine counts. The shares come from the samples.
- **The innermost call keeps its expression,** because a sample is always at a call that makes a value. A sample of the time can be at each instruction, so its innermost call has none.
- **A server has a file with samples for each of its processes,** which the memory of the process maps. Only the code of `write-seed --profile` has the tables that a sample needs, so a normal server stays 0.5 MB smaller. **Rejected: each process writes its samples at its end,** because the
  server ends some processes by a signal. **Rejected: one memory for all processes with a lock,** because a process that a signal ends inside of the lock stops all others.
- **Shown by:** [ProfileTest.jl](../../test/ProfileTest.jl). The short run has exact shares, and the long run of the same rounds has the same shares with at most 3 points of difference.

## 301. The run process calls the actions of `atexit` after the end of the run

**Built** ([Call.c](../../runtime/Call.c), [Task.gl](../../compiler/Task.gl), `library/standard.gl`). **The owner** approved the work on a branch on 2026-12-28. The points below are proposals of the assistant. `atexit(action)` of the library makes a task that does not
start, and `Base._wait2(nothing, task)` gives it to the run process. This is a third form of a function that exists: a task that waits for the end of the run ([how it works](../package/runtime/tasks.md#the-functions-of-atexit)).

```julia
function main()
    atexit(() -> println("second"))
    atexit(() -> println("first"))
    exit(3)                                  # prints "first" and "second", and the code stays 3
end
```

- **The rules are those of Julia:** the last action runs first, the exception of an action goes to the standard error and the others still run, and `exit` keeps its code when no action calls `exit` too.
- **An action runs in the first task,** after the run ended. So it can wait, and the other tasks go on then.
- **An action has no limit of its own.** Ctrl-C ends the action that runs, and the next one starts. A limit of the time ends the run together with its actions, which have the time that the run left. So an action that calls `atexit` for itself does not hold a test without an end. A signal that ends the process at once, such as `SIGKILL`, runs none.
- **The actions also run after `SIGTERM`.** The owner approved this on a branch on 2026-12-30. Stock Julia calls them in the middle of the code that runs, so no `catch` and no `finally` sees the signal. Here the run first ends at its next check, as at a time limit, and
  the program sees no difference. A C function without an end has one second, and then the signal ends it. The process ends with the same signal, and a second signal ends it at once, as in Julia ([how it works](../package/runtime/tasks.md#the-end-by-sigterm)).
  - *Rejected: an exception in the program, as at Ctrl-C.* A `catch` could take it, and then `kill` would not end the program.
  - *Rejected: a call of the actions from the handler,* as Julia does it. The signal can come at any instruction, such as in a search for free memory, and an action makes values.
  - *Not built: the same for `SIGQUIT`,* where Julia runs the actions too.
- **Rejected: a list of actions in the library,** which `main` calls at its end. The library does not see an exception that no `catch` takes, a full stack or Ctrl-C, and it can not change the start function of the program.
- **Rejected: `atexit` of C.** C calls such a function after the run process gave its memory back, and a function of a server ends without the end of its process.
- **Shown by:** [EndTest.jl](../../test/EndTest.jl), which compares 13 kinds of ends of an executable with stock Julia.

## 302. The check for a tuple behind an open call is an answer of the store

**Replaced** by [decision 323](#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows). The run compares the types in a tuple, so the compiler makes no such check, and the question is gone. **The owner** approved this decision on a branch on 2026-12-28.

- **What it was:** the compiler refused a call such as `measure(value)` with `value::Any` when a method such as `measure(pair::Tuple{Int,Int})` needed the types of the parts. The error of a call, or an empty text, was the answer of a question whose name was the slot of the call. So
  the bodies with the same call shared one comparison with the methods.
- **What it gave:** the first check of the whole editor needed 1,348 G instructions in place of 1,665 G, because 378,018 checks were for only 23,442 different calls.
- **Rejected: a table in the memory with the types of each method.** No record says which types a body used, as in [decision 284](#284-the-methods-that-can-fit-a-call-are-an-answer-of-the-store).

## 303. `deepcopy` copies the fields of a struct without its constructor

**Built** ([MadeType.gl](../../compiler/MadeType.gl), [MadeType.h](../../runtime/MadeType.h), `library/deepcopy.gl`). **The owner** chose this way on 2026-12-28. The points below are proposals of the assistant. The library has one method of `deepcopy_internal` for each value that has no other
method. It reads the fields by their names, copies each one, and gives them to a new function of the language: `Base._new_struct(value, fields)`. This function makes a struct of the type of `value` from the values of its first fields. The run process already had the entry for this, because
`Box{T}(value)` with a type that only the run knows needs it.

- **Only the library can call `Base._new_struct`.** The compiler takes it only in the method of `deepcopy_internal` that takes each value. A program could else make a value that the constructors of its struct refuse.
- **A struct that can change goes into `copies` before its fields are copied.** So a circle ends, and two uses of one value stay one value.
- **A struct that can not change is made at the end,** from all its copied fields. When no part of it can change, the copy is `===` to the old value, as in Julia.
- **The condition of a struct holds in the copy.** At the safety level 2, the method checks the `maintains` of each copy at its end, as for a `new` that leaves a field empty.
- **Rejected: way A, a copy method that the compiler writes for each struct.** The code of an executable grows with the count of its structs, because a call with an open type can reach each of them.
- **Rejected: way C, the whole copy in the run process.** It is the fastest way. But the C code must then know the rules of `Dict`, `Set` and `IdDict`, and it can not call a method that the program wrote for its own struct.
- **Shown by:** [DeepCopyStructTest.jl](../../test/DeepCopyStructTest.jl) and [DeepCopyTest.jl](../../test/DeepCopyTest.jl), which compare the copies with stock Julia: circles, one value at two places, numbers without a box, fields without a value, type parameters, a constructor that refuses the values, and an own `deepcopy_internal`.

## 304. The list of the living values has one way to each value

**Built** ([LiveValue.h](../../runtime/LiveValue.h), [LiveProfile.gl](../../server/LiveProfile.gl)). **The owner** approved the build on a branch on 2026-12-28, from the design in section 13 of
[the plan of the profile](../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md). The points below are proposals of the assistant. `giulia profile <branch> <function> --live` names the values that live at the moment with the most living bytes, and what
holds them. `giulia profile <instance> --live` does the same for the variables of an instance ([profile.md](../package/runtime/profile.md#the-values-that-stay-alive)).

- **Each value counts for the shortest way to it.** The sum of the list is then the number of living bytes. **Rejected: the bytes that become free when a holder goes away,** which is the exact answer for a value with two holders. It needs all pointers in both directions, so 2 to 3 times the memory in
  a run that has too little memory already.
- **Two runs of the function.** The first one finds the moment, and the second one stops there. Both take the same values, so a count of the taken bytes names the moment and no clock does. **Rejected: a list at each search,** because one list needs more time than the search.
- **A search comes when 1/8 more bytes can live, and not after equal parts of the taken bytes.** With a search after each 1/32 of the taken bytes, a run of 0.4 s needed 8.6 s, and now it needs 6 s.
- **A value on the stack belongs to the outermost call that has it.** A call often gives its table to the calls inside of it, so the innermost call would be the answer for each value. **Rejected: the call whose frame has the word,** because a function saves the registers of its callers in its own frame.
- **Some code before each entry of the machine notes the registers,** only in the process that makes the list. **Rejected: the descriptions of the C compiler for each frame** (`.eh_frame`), because `giulia` has none
  ([decision 171](#171-a-small-build-leaves-out-the-names-for-a-debugger)), and they need 65 kB, which is 6.9 % of `giulia`. Without the registers, a value that only a register holds belongs to the innermost call, which can be a wrong one.
- **A copy of the process of an instance makes the list.** So the instance keeps its pages as they are, and a fault of the walk does not end it.
- **Shown by:** [LiveProfileTest.jl](../../test/LiveProfileTest.jl). Thirteen functions each keep one kind of value too long, and the first three rows name the cause of each one. The sum of the types is the number of living bytes.

## 305. The connections are code of the library, and not names of `call_system`

**Built** in part 4 of step 4 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([socket.gl](../../library/library/socket.gl), [pipe.gl](../../library/library/pipe.gl), [address.gl](../../library/library/address.gl)). **The owner** approved
the design of step 4 on 2026-12-25. It had seven names of `call_system` for the connections: `:socket`, `:bind`, `:listen`, `:accept`, `:connect`, `:getsockname` and `:lookup`. **The points below are proposals of the assistant.**

- **The library calls the C functions with `ccall`,** and the run process has no new entry. Only the wait, the read, the write and the end of an open file go through `call_system`, as for a pipe, because the list of the tasks that wait is there.
- **Why:** an executable that opens no connection has no code for one, and a change of the connections needs no new seed.
- **The bytes of a C address are an array of the library.** The library writes the family, the port and the address in the order that Linux on this processor has.
- **`TCPSocket` and `PipeEndpoint` are below one abstract type,** `LibuvStream`, and each one has one field, a `StreamState`. The shared code works on this struct, so each type in it is exact. A field of the state says if the stream still takes writes after the last byte that it reads.
- **Rejected: the same fields in both structs,** and shared methods for each `T<:LibuvStream`. In the general code of such a method, a field has an open type, so a comparison such as `stream.writes > 0` brings the comparisons of all types into the file. An executable that runs one program then had 692 kB
  in place of 557 kB. With the state it has 566 kB.
- **`close` waits for the writes of other tasks,** as in Julia. The last of these writes closes the file. A read in another task that finds the end of the bytes does not wait for them.
- **The search for the address of a name uses `getaddrinfo_a`** of the C library, which runs in a thread of this library. The thread takes no signal, and it does not touch the memory of the program: the name and the answer are in memory of `calloc`. A task looks at the state of the
  search after 1 ms, and then after longer times up to 16 ms.
- **Rejected: `getaddrinfo` in the task.** No other task runs until the answer comes, which can take 5 s for a computer that does not answer.
- **Rejected: a process for each search.** Its start costs more than most searches, and a signal of it reaches the program.
- **Rejected: a thread of the run process.** Threads are step 5 of the plan.
- **Shown by:** [SocketTest.jl](../../test/SocketTest.jl), which runs each case in Giulia and in stock Julia.

## 306. All monitors of a program share one open file, which its start gives them

**Built** in part 3 of step 4 of [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md) ([monitor.gl](../../library/library/monitor.gl)). **The owner** approved on 2026-12-29 that all watched folders of a program share one watch, through a line at its start.
The other points below are proposals of the assistant.

- **The line is `with(WATCH_PLACE => make_watch_place()) do … end`,** a scoped value as the place of the log ([decision 295](#295-the-log-has-one-scoped-value-which-the-start-of-a-program-gives)). A task that starts inside of it has the place too. Without the line, each monitor has an open file of its own.
- **Why:** Linux gives a user 128 open files of `inotify` at one time, the sum over all programs. The explorer of the editor watches the opened folder and each folder shown in it, so a folder with 165 folders in it needs 166 of these files. Then no other program of this person gets one.
  With the line, the explorer takes one file and 166 watches, and Linux gives a user 524,288 watches on this computer.
- **One task at a time reads the file for all monitors.** It gives each change to the monitors of its folder, and the tasks that wait for another monitor look at their own lists again.
- **The end of a monitor wakes up the task that reads.** This task waits for a second number of the same open file, and `close` closes this number. The file stays open for the other monitors.
- **Rejected: the list of the monitors in the run process.** It needs no line at the start, but new code in C, a new seed, and bytes in each executable.
- **Rejected: a task in the background that reads for all.** A monitor of an instance must also work in the next request, and no task has to run between the requests.
- **Shown by:** [MonitorTest.jl](../../test/MonitorTest.jl), in which 200 watched folders use one file of `inotify`, and the cases with several monitors run with and without the place.

## 307. A list from a rule without brackets is a call of the library

**Built** ([generator.gl](../../library/library/generator.gl), `parse_generator!` in [Parser.gl](../../compiler/Parser.gl)). **The owner** approved step 4.3.2 of [the values of Julia](../../plan/pending/the-language-gets-the-values-of-julia.md) on
2026-12-25. The points below are decisions of the assistant.

- **The rule:** `(f(x) for x in items if test(x))` is the call `Base.Generator(x -> f(x), Base.Filter(x -> test(x), items))`, and a second `for` puts `Base.Flatten` around it. The parser makes these calls, and the printer writes the rule
  again. So the checker, the code and the store have no new kind of value, and a program that uses no rule needs no group of the library.
- **The variable of the rule has the type of the items.** The compiler sees the list beside the closure, so it gives the argument of the closure this type. Each other closure without a written type has `Any` there.
- **`(x for x in items)` calls no function.** The parser writes the name `:x` in the place of the closure, and the generator gets `identity`, as in Julia. The printer needs the name to write the rule again.
- **The functions for a rule take each collection whose items a loop computes.** `Generator`, `Filter` and `Flatten` stand below the abstract type `ComputedItems`, with `Take`, `Drop`, `Count` and `PartitionIterator`. Julia has no such type: there, the
  functions take each value. A method for each value would take each open call of `sum` or `any`, and the compiler would then lose the type of its result.
- **Each of these functions has a written result type,** such as `Any` for `sum`. A method can give a closure of its own only to such a function.
- **The type of an empty result** is the one that the compiler knows, as for a list with brackets ([decision 288](#288-an-empty-list-from-a-rule-has-the-type-that-the-compiler-knows)). The zero of a `sum` comes from `eltype` of the items, because a
  call that selects its method in the run knows no type before it.
- **Rejected: a list in the place of the rule,** as the converter of ProjecturEd writes it. It computes the items behind the one at which `any` or `first` stops, and it takes memory for all of them.
- **Rejected: a loop that the compiler writes for `sum`, `any` and each other known function.** A function of a program that takes a rule would need the value all the same.
- **Shown by:** [GeneratorTest.jl](../../test/GeneratorTest.jl), [GeneratorValueTest.jl](../../test/GeneratorValueTest.jl) and [GeneratorPairTest.jl](../../test/GeneratorPairTest.jl), 232 calls with several lists each beside stock Julia, 21 of them with the order in which the rule and the call compute.

## 308. A number is a part of the type of a struct, and the definitions say what a type parameter stands for

**Built** on 2026-12-29, in step 1 of [the plan of the matrices](../../plan/pending/a-matrix-is-a-type-of-the-library.md#the-design-of-step-1) ([Val.gl](../../compiler/Val.gl), [Tuple.gl](../../compiler/Tuple.gl), [TypeMatch.gl](../../compiler/TypeMatch.gl),
[MadeType.h](../../runtime/MadeType.h)). **The owner** approved the build on a branch on 2026-12-29. The points below are proposals of the assistant. It is the general form of [decision 236](#236-a-whole-number-is-a-part-of-a-type-first-for-the-abstract-types-of-the-arrays).
[language.md](../package/compiler/language.md#a-number-as-a-part-of-a-type) has the rules for a program.

```julia
struct Point{N,T}
    parts::NTuple{N,T}
end
get_size(point::Point{N,T}) where {N,T} = N      # 2 for Point((1, 2)), which is a Point{2,Int}
```

- **The name of the type is its text,** `Point{2,Int}`, with the number in it. So a type with a number has a layout, a description and code of its own, as each other type in braces, and no other table.
- **`NTuple{N,T}` is `Tuple{Vararg{T,N}}`,** a tuple type with a counted part at its end. With a number for `N`, it becomes `Tuple{Int,Int}`, so exact code knows nothing of the count. Without a number, it becomes `Tuple{Vararg{T}}`.
- **A type parameter has no written kind.** The compiler finds from the definitions what it stands for: a type (`value::T`, or a limit), a count (`NTuple{N,T}`, `AbstractArray{T,N}`), the value of a `Val`, or nothing certain (the `K` of a `Tag{K}` that no field names).
  The search goes through the braces of other structs, so `f(point::Point{N}) where {N}` knows that `N` is a count from the field of `Point`.
- **In exact code, the number is a literal.** In a general code, `%part(Val{N}(), 3)` reads it from the word of the selection, where the 3 says that it is a count. A count is an `Int` there, so `1:N` needs no test. A value without a certain kind has the type `Any`.
- **A call whose values leave a type parameter without a type is an error,** also for `Holder(nothing)` with a field `value::Union{Nothing,T}`. Julia throws an `UndefVarError`, so no program loses a result. When only the run knows the value, the run stops.
- **Rejected: a mark in the text,** such as `struct Point{N::Int,T}`. Julia does not read it.
- **Rejected: each type parameter in a value place as a value of the type `Any`.** The loop `for index in 1:N` in a general code then selects a method of `:` in the run for each call.
- **Rejected: a number of another type than `Int` or `Bool`,** such as the `0x01` of `Tag{0x01}`. It is another type than `Tag{1}` in Julia, and the word of a part has no room for the type of the number.
- **Shown by:** [NumberParameterTest.jl](../../test/NumberParameterTest.jl), which compares each form with stock Julia, with a type that the compiler knows and with one that only the run knows, and the random structs and calls of [NumberParameterComparison.jl](../../test/NumberParameterComparison.jl).

## 309. A test can wait for the machine code of a function, and `set` names only a missing function that a test calls

**Built** behind the variable `GIULIA_LATE_CODE`, which only the tests of Giulia use, in step 2 of [the plan](../../plan/pending/a-test-makes-only-the-machine-code-that-it-calls.md) ([LateCode.gl](../../server/LateCode.gl), [LateCode.c](../../runtime/LateCode.c)). **The owner** decided on 2026-12-29
that the run of a test can wait for the compiler at the first call of a function, and that a program, an instance and an executable never wait. **The owner** also decided that `set` says nothing about a function that LLVM can not compile when no test calls it. The points below are proposals of the
assistant.

- **Why:** the tests of a large program reach many more functions than they call. In the whole ProjecturEd, the first run of the tests makes 108,243 functions, and the tests call 290 of them.
- **A function that LLVM can not compile is a fault of Giulia,** and not of the program. `build`, `run` and `start` need all functions, so they still name it.
- **All data is there before the tests start.** A run reads the description of a type without a call, so it can not ask for it. A run that finds a description later gives the type two numbers, and `isa` is then wrong.
- **Each missing function has an entry of its own.** The table has the address of this entry in the place of the code. The entry waits for the code and then goes to its start, with each register as the call left it. So the code of the callers is the same as in an executable.
- **The wait has a stack of its own.** So the wait does not change how deep a test can call.
- **The processes share one state for each function,** in a common memory. Each step from one state to the next is one instruction of the processor. So signal 9 can end each process at each moment, and no function stays between two states. The language has no such instruction, so these steps are in C.
- **The store gets only the functions that a test called,** after the last test and in the order of the request. So it does not depend on the time that a process needed ([decision 290](#290-the-store-does-not-depend-on-the-order-of-the-work)).
- **Rejected: an address without access for each missing function, and a wait in the handler of the signal.** A test can call a C function that takes the signal `SIGSEGV` away, and the next late call then ended the process of the test.
- **Rejected: a pipe for the questions.** A test can make processes of its own, and two of them can mix their answers.
- **Rejected: the code of a function together with the data that it names.** The type of another function that nobody called is then not there.
- **Shown by:** the random comparison `late-code` ([LateCodeComparison.jl](../../test/LateCodeComparison.jl)) and [LateCodeTest.jl](../../test/LateCodeTest.jl).

## 310. The steady clock of a test stands still while the test waits for machine code

**Built** with decision 309 ([Call.c](../../runtime/Call.c), `read_steady_time`). **The owner** decided this on 2026-12-29. A test that declares `outside_effect` has the clock of the system. `time_ns()` does not count the time in which the test waits for a function, so a test that measures a key press
does not measure the compiler. `time()` is the time of the system. The limit of a test counts the time of the processor, so it does not count the wait either.

- **A process that a test makes counts its own waits.** So the values of `time_ns()` in two processes can differ by their waits.
- **Rejected: the wait counts.** The first run of such a test then gives another number than each later run.
- **Shown by:** "the steady clock of a test stands still while it waits for a function" in [LateCodeTest.jl](../../test/LateCodeTest.jl).

## 311. `...` takes each value that a `for` loop takes

**Built** ([TupleCheck.gl](../../compiler/TupleCheck.gl), `put_elements_call!` in [Iteration.gl](../../compiler/Iteration.gl)). **The owner** agreed on 2026-12-29 that `...` takes each value that a `for` loop takes. The points below are decisions of the assistant.

- **The rule:** a value before `...` that the run process can not walk through goes to the hidden function `%list_elements`, which calls `iterate` until the end and gives an array. A value of an open type went this way before. Now a value
  with a known type goes this way too, when the program or the library has an `iterate` for it. A list from a rule, `take(items, 2)`, a `Set`, a `Dict` and an own struct are such values.
- **`Tuple(items)` is `(items...,)`.** The reader makes the same node for both, with the name `Tuple`, and the printer writes `Tuple(items)` again. `NamedTuple{names}(values)` already worked so.
- **The elements come at the moment of Julia:** the code computes each value of the call, and then it asks the first list for its elements. A test notes the order in which a rule and a call compute.
- **The compiler gives the elements the type `Any`.** So a call with such a list selects its method in the run, and [a list whose count only the run knows](../package/compiler/language.md#a-method-with-any-number-of-values-and-the-elements-of-a-list) can not go to each function. The exact type
  is in the value, so `typeof(Tuple(x for x in items))` is the one of Julia.
- **Behind a `;`, the elements are pairs of a name and a value.** `f(; items...)` calls the hidden function `%name_elements`, which gives a tuple with names, as `merge(NamedTuple(), items)` of Julia does. A value of the type `Any` calls it too, and it gives a
  tuple with names back as it is. A value whose type is a tuple with names needs no call.
- **The order is the one of the loop.** `f(set...)` and `for item in set` call the same `iterate`, so both give one order, in each store and in each run. It is the order of insertion, where Julia has the order of its hash table.
- **Rejected: a method of `Tuple` in the library,** such as `Tuple(items) = (items...,)`. `Tuple` is a type of the language, and each program that uses it would take the function and its result `Any`, also for `Tuple(pair)`, whose type the compiler knows.
- **Rejected: a rule as the parts of a list with brackets.** `f((g(x) for x in items)...)` could make the list `[g(x) for x in items]` without a call of `iterate`. This is the faster code for the form with the rule as the last value. It gives the same result, so it can come later.
- **Shown by:** [IterateListTest.jl](../../test/IterateListTest.jl), the calls of each form beside stock Julia.

## 312. The days and the moments of Julia are a group of the library, without a module

**Built** on 2026-12-29 ([date.gl](../../library/library/date.gl)). **The owner** approved on 2026-12-29 that a small part of the package `Dates` becomes a group of the library. **The points below are proposals of the assistant.**

- **A program writes `Date("2026-11-24")` and not `Dates.Date("2026-11-24")`,** because the language has no modules. The converter of ProjecturEd takes the name of the module away.
- **The group has what the packages of the editor call:** `Date`, `DateTime`, eight periods, a move by a period, the difference of two times, the comparisons, `format`, the read of a text, `now`, and the seconds since 1970.
- **The code follows the package of Julia** where a rule decides the result: the count of the days, the parts of a day, and the codes of a format. [THIRD-PARTY.md](../../THIRD-PARTY.md) has the row.
- **A code that is not there is an error,** and no letter goes into a text as it is. So a program that uses the name of a weekday stops, and it does not write a wrong text.
- **`==` and `<` of two periods with different units compare counts,** as in Julia. Without own methods, `Week(1) == Day(7)` would be `false`, because the types differ.
- **Rejected: `Dates` as a package that the converter reads.** It has 132 definitions that a loop with `@eval` makes, a parser that makes its code from the types of a format, and generated functions. 112 of its methods are needed, and each program would carry the rules for the others.
- **Rejected: the names `Date` and `DateTime` in a branch that only some programs take.** The formats of ProjecturEd, its files of values and the package JSON all use them.
- **Shown by:** [DateTest.jl](../../test/DateTest.jl), and [DateComparison.jl](../../test/DateComparison.jl) with random times in each round of the comparison `library`.

## 313. A test process gets a folder on the disk, and its parent removes it

**Built** in [ProcessFolder.jl](../../test/ProcessFolder.jl) and [Workers.jl](../../test/Workers.jl). **The owner** approved the change on 2026-12-29, a proposal of the assistant. Each process of the tests gets a folder in `/var/tmp`
as `TMPDIR` ([how it works](../guide/testing-guide.md#how-the-test-command-works)). A run of `comparison/compare.jl` makes such a folder for itself.

- **Why:** a process that gets `SIGKILL` removes nothing, and each limit ends a process in this way. On a computer with `/tmp` in the memory, 54 folders with a store or a server of Giulia held 2.3 GB of it on one afternoon.
- **The time stays the same.** On 2 cores and two runs each, `ServerTest` took 16.0 and 16.2 s with its files in the memory, and 16.1 s two times with its files on the disk. A round of the comparison `servers` took 17.9 to 18.2 s in both places. These runs do
  not show the time beside heavy work on the disk.
- **A stopped parent:** the name of a folder has the number and the start time of the process that must remove it. The next run removes each folder whose process does not run any more. The number alone is not enough, because the system gives it to another process later.
- **A sandbox or a container** can have a namespace of processes of its own, and then sees no process of the others. So the name also has the number of the namespace, and a run removes only folders of its own. Without this number, a process in a sandbox removed the folder of a process that ran.
  **Cost:** the folder of a run that a signal ended together with its sandbox stays in `/var/tmp`, until the system deletes old files there.
- **A text for a person stays in `/tmp`,** because the parent writes it. So the comparison `prints` prints a program with a difference, and writes no file for it.
- **Rejected: the tool that limits a job gives the folder.** It would help only the runs that use such a tool, and it would also delete the texts for a person.
- **Rejected: a removal by the process itself, at a softer signal.** A process that does not answer or has no memory can not do it.
- **Shown by:** "no temporary file of a job stays" and "the next process removes the folder of a process that a signal ended" in [WorkersTest.jl](../../test/WorkersTest.jl).

## 314. Two closures of one place in the text are the same

**Built** ([Closure.gl](../../compiler/Closure.gl), [Machine.c](../../runtime/Machine.c), `is_same_part`). **The owner** chose this way on 2026-12-29, as way B of [the plan](../../plan/done/two-equal-closures-are-the-same.md). The points below are proposals of the assistant.

```julia
function make(value::T) where {T}
    return other -> other + 1
end

make(1) === make("a")          # true, as in Julia
```

The type of a closure names the machine code that makes it, so the two calls give values with two types. In Julia, the type of a closure names its place in the text, the type of the value in each variable, and each type parameter that the closure uses.

- **The types stay, and the comparison changes.** `===`, `==`, `isequal`, `objectid` and `hash` compare the place in the text, the type parameters that the closure uses, and the values of the variables. A struct such as `Held{F}` with such a closure in its braces follows the same rule.
- **Two closures that are not the same can have one `objectid` and one `hash`,** when only a closure in the type of a type parameter tells them apart. The number of such a type comes from the place of its closure alone, because one code can
  know a type of a variable that another code does not know. Two closures that are the same always have one number.
- **`typeof(a) === typeof(b)`** has the two values, so it gives the answer of Julia. When a program compares only two types and a variable has an open type, no answer is right for each value. Then the run ends with a message, as `isbitstype` does. It never gives a wrong answer in silence.
- **A closure can use the type of another closure,** as `() -> T[]` does in `make_typed(hold(1.5, 1))` with `hold(value, size::S) where {S} = () -> value`. Julia has another `T` for `hold(nothing, 1)`, and the type here is the same one. Then `===`, `==`, `isequal` and
  `typeof(a) === typeof(b)` of two such closures end the run with the message too.
  - **Price:** `f === f` ends the run for such a closure `f` without a variable, where Julia gives `true`. Each value of its type has one address, so nothing says that the two are one value. With a variable, a value of an open type at one address is
    itself. A closure that does not use the type parameter is not concerned.
- **A closure of a method without type parameters has no mark of its place,** because one machine code makes it. When a variable has an open type, Julia still gives two values two types. The type here is one, and `typeof(a) === typeof(b)` gives `true`
  in silence (fault 452). `===` of two values of `struct Tag{F} end` with such a type for `F` does this too, because no field holds the closure. A mark for these closures gives the answer of Julia there, and it ends the run at each `S === T` and each `Dict` with such a type as a key. So it needs a count in the programs that people run first.
- **Values that are no closures keep their way.** The new comparison starts only after two type numbers differ and both descriptions have the mark for such a closure.
- **A method with one type parameter for two arguments still sees two types.** `f(a::F, b::F) where {F}` takes no two closures that two codes made, because the selection of a method reads the type numbers. `value isa F`, `S <: T` and the type of `[a, b]` read them too, so they give another answer than Julia
  ([language.md](../package/compiler/language.md#closures-and-functions-as-values)).
- **Rejected for now: way A,** a type of a closure that names what Julia names. The general code must then make the type of each closure in the run, and all names of these types in the store change. It is a later step, for a program that compares the types of closures.
- **Shown by:** [ClosurePlaceTest.jl](../../test/ClosurePlaceTest.jl), which compares each pair with stock Julia, and the random comparison `closures`.

## 315. A build keeps the list, the names and the texts of its functions for the next build

**Built** ([KeptBuild.gl](../../server/KeptBuild.gl), [KeptSlots.gl](../../server/KeptSlots.gl), the table `kept_builds`). **The owner** decided on 2026-12-29 that a build takes what it can use again from the store, and never from the file of an earlier build. The points below are proposals of the
assistant. A build of the whole editor searched 130,000 functions, and made the name of each type and the reason of each condition, also when one body changed. Now the store keeps these parts, and a build makes only those of the functions that changed.

- **The file has the same bytes as without a kept build.** So a kept build only saves work, and the store can drop it at each time.
- **Why not the file of the last build:** a person can move it, strip it or delete it, and a build would have to check each byte that it takes. The rows of the store change only together with the store.
- **Two programs are compared, and not their numbers.** So the kept build can come from another branch or from a program that is no parent.
- **The list keeps one reason for each function and each type.** When a code does not name any more what it brought, the build searches again, also when another code needs the same function. In 100 edits of the whole editor, a second reason would save one search of 25.
- **Another type of a result needs a new search.** An open call counts the type of the result of each method as made. These types have no reason of their own, because they stay as long as the code of the open call and the result types of its methods stay.
- **The code of an open call can change without a new search,** because the compiler copies small methods into it: without this rule, each edit of a small method behind an open call would need a search. It needs one when the code names other slots that the file does not hold, because the table of the file
  has a place for each of them.
- **A new method of an old function needs a new search,** although most of them change no open call of the file. The rule needs no knowledge of the selection.
- **A change that can reach the text of another function makes all texts again:** a new name, another content of a struct or a constant, another signature, and a name that two definitions have. These edits are rare beside those of a body, and a rule for each of them would be a second place that knows how the server
  writes a text.
- **A row belongs to the program of the server, and not only to its compiler.** The rules for the list and the texts are code of the server, and a row of another server can have other parts.
- **An edit has no work with it.** Only a build writes and reads a row.
- **The row has six columns,** with all numbers in one value and all texts in another one. Each process that opens the store reads the text of all its tables. With a column for each part, 16 columns, each request needed 42,000 instructions more, 2.3 % of `show` of one function.
- **Cost:** a row for each start function, branch and safety level, and at most 8 rows.
- **Rejected: a record for the texts of each function,** as for the answers of a question. The records of 130,000 functions need more time to read than the parts of the file.
- **Rejected: to continue the search after a new type or a new open call.** The store must then keep each method that waits for a type.
- **Shown by:** the random comparisons `build-texts` and `builds` ([ExecutableComparison.jl](../../test/ExecutableComparison.jl)), and "a build takes the names and the texts of the last build" and "a build keeps the list of the functions when an edit changes only bodies or adds functions" in
  [KeptBuildTest.jl](../../test/KeptBuildTest.jl).

## 316. A question about a type takes a value of an open type, and the run tests it

**Built** on 2026-12-29, as a part of step 1 of [the plan of the matrices](../../plan/pending/a-matrix-is-a-type-of-the-library.md#the-design-of-step-1) ([TypeQuestion.gl](../../compiler/TypeQuestion.gl), [LanguageText.gl](../../compiler/LanguageText.gl)). **The owner** approved it on
2026-12-29. The points below are proposals of the assistant. [language.md](../package/compiler/language.md#the-questions-about-a-type) has the rules for a program.

```julia
struct Tag{K}
    value::Int
end
kind(tag::Tag{K}) where {K} = K                  # a type for a Tag{Int}, and a number for a Tag{3}
name(tag::Tag) = nameof(kind(tag))               # :Int64 for a Tag{Int}, and a MethodError for a Tag{3}
```

- **The checker takes each value that can be a type.** Without this rule, it refuses `nameof(kind(tag))`, because `kind` gives a value of the type `Any` since a number can stand in the braces ([decision 308](#308-a-number-is-a-part-of-the-type-of-a-struct-and-the-definitions-say-what-a-type-parameter-stands-for)).
  `<:`, `isa` and `convert` had this rule already.
- **The questions are** `nameof`, `supertype`, `get_type_without_braces`, `isabstracttype`, `isconcretetype`, `isstructtype`, `ismutabletype`, `isbitstype`, `fieldnames`, `fieldcount`, `hasfield`, `fieldtype` and `subtypes`.
- **A value that is no type gets the answer of Julia:** `false` for the five tests of the kind of a type, a `TypeError` for `fieldcount` and `fieldtype`, and a `MethodError` for each other question. `get_type_without_braces` is no function of Julia, and it throws a `MethodError` too.
- **The test is a method of the language in its own source,** such as `language nameof(Any)`, with the lines `if value isa Type`, `return nameof(value)`, `end` and a `throw`. So the machine code, the summary of a function and the run process know nothing new, and a program has one copy of each method
  that it needs.
- **A value that is never a type stays an error of the definition,** as in `nameof(5)`. In exact code, the types of the call bring such a value. Then the code throws the exception of Julia, and the caller gets a warning. The five tests give `false` there without a warning.
- **The limits of a question stay:** a union, `Type`, a vector for `supertype`, and a type whose fields Julia has and the language does not. The run ends there, and no `catch` takes this end.
- **Rejected: machine code for the test in each caller.** It is faster by one call, and each question then needs its own code, its own steps in the summary of a function, and its own exceptions.
- **Shown by:** "a question tests in the run whether its value is a type, as in stock Julia" in [TypeQuestionTest.jl](../../test/TypeQuestionTest.jl).

## 317. A missing form is an exception in an executable

**Built** by [the plan](../../plan/done/a-missing-form-is-an-exception-in-an-executable.md). **The owner,** 2026-12-29: in an executable, a form that Giulia does not have yet throws an exception of its own type. The text also goes to the error output of the program, when a `catch`
takes the exception too, one time for each place. Without a `catch`, the program ends as before. A test, `evaluate`, `explain` and the random comparisons still end at such a form. **The points below are proposals of the assistant.**

- **Why:** the editor has a `try` around each operation, because it must go on when one part of it has a fault ([decision 50](#50-a-fault-is-an-exception)). One missing form in one operation closed the window, and the document was lost.
- **Why a test still ends:** a program with a `catch` could go another way than in Julia, and nobody would see it.
- **The type is `MissingFormError`, with the field `msg`.** It is a type of the language, as `ConditionError` is. A program can not make one as a value.
- **`stop_at_missing_form(text)` throws one for the converter.** **The owner,** 2026-12-29: a method that the converter can not write, and whose body only stops, must always write its message to the error output too. Such a body stands for a form
  that Giulia or the converter does not have yet. So it calls this function in place of `error(text)`, and the call stops exactly as a missing form does. A test then ends at such a body, where a `catch` took the `ErrorException` before.
- **Why a function with a name of its own:** the exception as a value could be thrown without the text in the error output, and a program could keep it or change its text. With the function, the run process alone makes the exception. **Rejected:** a mark at `error(text)`, because
  one function would then have two meanings.
- **The process writes the text for each handler,** also for a `finally` and a task. A `finally` with a `return` and a task that nobody waits for lose an exception too.
- **A place is the call together with the text,** because one call in a function of the library can come to a missing form for many types. After 1,000 places the process writes no more of them: a text can hold a value of the program, such as an exponent, so a loop could
  else write new texts without an end.
- **A declaration says nothing about this exception,** as it says nothing about a full stack: Julia throws nothing there.
- **The switch is one place of the run process,** which an executable sets at its start. The code of a program is the same in a test and in an executable, so a kept result of a test stays right.
- **`GIULIA_MISSING_FORM=stop` ends the run in an executable too.** The random comparisons need it, and they test the same file that a person gets. **Rejected:** an option of `giulia build`, with which a comparison tests another file.
- **The run process takes away the types that are not complete,** when a missing form or a full stack comes in the middle of the work on them. Without this, the next use found a half made type, and the same call gave another answer the second time.
- **Shown by:** [MissingFormTest.jl](../../test/MissingFormTest.jl).

## 318. A dictionary from pairs of different types has the types of a list from a rule

**Built** ([dictionary.gl](../../library/library/dictionary.gl)). **The owner** approved on 2026-12-29 that `Dict(:width => 1, :title => "x")` works as in Julia. The points below are proposals of the assistant. [library.md](../package/library/library.md#the-dictionaries) has the rule.

- **The keys go into one list from a rule, and the values into another one.** The types of the two lists are those of the dictionary. Julia joins the types of the entries of a `Dict` with `promote_typejoin`, one entry after the other, and it has the same rule for `[x for x in items]`. So the library needs no new
  code in the compiler or in the run process.
- **Rejected: the rule of an array** ([decision 285](#285-the-array-and-the-variable-whose-values-have-two-types)). `[1 => 2, 1.5 => 3]` changes the `1` into `1.0`. `Dict(1 => 2, 1.5 => 3)` keeps the key `1` in Julia, and is a `Dict{Real,Int}`.
- **`IdDict(1 => 2, 1.5 => 3)` is an `IdDict{Any,Int}`,** because Julia joins no types there: the keys or the values have a type only when all pairs have it.
- **Pairs of one type have a method of their own,** so the compiler knows that `Dict(:a => 1, :b => 2)` is a `Dict{Symbol,Int}`. For pairs of different types it knows only `Dict`.
- **Rejected: one method `Dict(entries::Pair...)` for all pairs,** as Julia has it. It would also take `Dict(pairs...)` when only the run knows the count. But a method with a repeated argument and no type parameter has one code for all calls, so the compiler did not know the type for pairs of one type.
- **Shown by:** [DictionaryTypeTest.jl](../../test/DictionaryTypeTest.jl). 150 dictionaries from random pairs, with known and with open types, have the type, the entries and the print of stock Julia, in the order in which the program put the keys in.

## 320. The search for callers goes over the readers of a name once

**Built** ([Query.gl](../../compiler/Query.gl), `add_name_readers!`, and [ShowAnswer.gl](../../server/ShowAnswer.gl), `add_old_name_readers!` and `add_old_made_slots!`). **The owner** approved the repair on a branch on 2026-12-29. The points below are proposals of the assistant.
The answer of `set` names the callers of each method whose result type changed, and a new method has a new result type. A function that calls `item.title` reads the questions about the name `getproperty`, and all methods of this name have the same readers. The search went over these readers again for
each method. Now it goes over them once for each name, and writes down two lists: the callers of each slot, and the slots that the compiler makes from each method.

- **Where the product came from:** the methods of a name times its readers. A call with known types reads only the result type of its own method, so a name of the program with 400 methods and 400 callers never had this cost. The functions of the language with own methods have it, such as
  `getproperty` and `==`, and each call that selects its method in the run.
- **What it gives:** one `set --whole --all` of the whole editor into a new store needs 247 s in place of 478 s, and both answers are the same 9,759,226 bytes, with 38,434 callers. The part with the search needs about 5 s in place of about 240 s. This is one run of each server with 4 processors.
  The largest memory is 9,865 MB in place of 9,688 MB. It comes at the end of the request, when five more processes work, and not in the search.
- **The search in the program before the edit does the same** (`OldReachedLists`). It reads the readers from the store, so an edit that gives many methods another result type also needs one statement for each name, and not one for each method.
- **The lists live as long as the search,** as the answers in `ReachedLists` do. Nothing new goes into the store.
- **The order of the callers stays,** because the lists have the order of the readers.
- **Rejected: one table for all names,** as the search for the functions that can not run has it (`CallerSearch`). It gives the callers in another order. For the source of the compiler it needs 75 ms in place of 35 ms, because it asks for each caller again if it read the name.
- **Rejected: an option that leaves the list out of the answer.** The converter sends `--all` to get each error, and does not read the callers. But the search is now 2 % of the time of this request, so the option would give almost nothing.
- **Shown by:** the server before the repair and the one after it beside each other: 192 random edits and 960 queries give the same texts, with 9,160 callers, and so does the text of the whole editor. The row "the whole answer about 400 own methods of `getproperty` with a new result type" of
  [run-measures.jl](../../test/run-measures.jl) guards the growth: 1,754 million instructions in place of 9,255 million.

## 321. The test files that hold the server copy one prepared store

**Built** in [PreparedStore.jl](../../test/PreparedStore.jl) and [TestFiles.jl](../../test/TestFiles.jl). **The owner** agreed on 2026-12-29 to the change, and on 2026-12-30 to the limit of 700 G instructions for the store. The rest is a proposal of the assistant.
[The testing guide](../guide/testing-guide.md#the-prepared-store) says how it works.

- **Why:** `ServerProgramTest`, `TestProgramTest` and `ReaderProgramTest` each put the server or the compiler into an empty store and compiled it there. That was 1,574 G instructions together, and more than half of it was for this program. Two of the files needed a higher limit than the others.
- **The branch `server` comes first,** and the program of the compiler tests starts with it, although this program has no store: 31 functions of `compiler/EmptyStore.gl` and `NoStore.gl` take the place of those of the server. All other machine code stays valid. A store
  with the compiler first would not serve the tests of the server.
- **Measured, in instructions, in three runs:** the store costs 547 G. Then `ServerProgramTest` needs 339 to 347 G in place of 861 G, `TestProgramTest` 197 G in place of 442 G, and `ReaderProgramTest` 163 G in place of 271 G. The store grows with `main`: three states of `main` on 2026-12-29 gave 547 G, 560 G and 562 G.
- **The store and its files have the normal settings.** With `copy limit=0`, the store costs 492 G. But the servers in the tests of `server-tests` read the same variable, and six of these tests count the functions that get a copy of another one.
- **The store stays in `build` under a key,** so a run that repeats a test does not pay for it again. A checkout keeps one store, because it needs some hundred MB.
- **The store has a limit of its own, 700 G.** The count of the run that made it stays beside it, so each later run checks the limit too. Without a limit, the growth of the server would hide in a step that belongs to no file.
- **A file over its limit runs one more time, and the second run counts.** In a new checkout, the first run also pays for the work of Julia to compile the tests, 17 points of the limit for `TupleTypeTest`. [The check of each day](#211-a-test-file-has-a-limit-and-the-sum-of-all-files-has-none)
  does the same.
- **Cost:** the first run of one of these files alone, after a change of the compiler, needs about 300 G more than before. A machine that has to make the store starts its files later.
- **Rejected: a store with the compiler alone.** It costs 109 G without copies, but the tests of the server can not start with it, and `TestProgramTest` then still pays about 225 G for the machine code of the checker.
- **Rejected: a store that takes the changed files as an edit.** An edit costs less than a new store. But the outcome of a test could then depend on the history of the store.
- **Shown by:** "the parts of the files have each file one time" and "a file has a limit, and the sum of all files has none" in [WorkersTest.jl](../../test/WorkersTest.jl), and "each thing that makes the prepared store changes its key" in
  [ServerProgramTest.jl](../../test/ServerProgramTest.jl).

## 322. A name belongs to a namespace, and each definition has versions

**The versions of the definitions are built. The rest is planned** in [the plan](../../plan/pending/a-name-belongs-to-a-namespace.md). **The owner** made the model on 2026-12-29 and 2026-12-30, one point at a time. [Names, groups and versions](names-and-versions.md) describes it. The way to build it is a
proposal of the assistant, and the owner approved it with the plan on 2026-12-30.

- **What it says:** a function has no name of its own. A namespace gives it a word, and in one namespace a word means one thing. A group is only an ordered view. A definition can stand in many of both, and has a default one of each. A version of a function covers the exact versions of its
  methods, and it never changes. A method and a call refer to a function without a version.
- **Why:** today a new function of an agent can take the place of a function of the library that has the same name, with no message. And the small number in `isspace₄₂` says neither what the function is nor whether two of them are related.
- **The library has no special rule.** The owner: "I think the library shouldn't be handled specially".
- **It takes the place of the small number of [decision 44](#44-a-name-has-its-number-only-where-the-name-is-not-enough),** when it is built. Until then, decision 44 holds.
- **`using`, `import` and `export` are operations on the store,** and no words of the language. A text of a program has none of them, and also no `module`.
- **Rejected: a new text always makes a new function when only the library has the name.** It is a special rule for the library.
- **Rejected: a link that sees each new word at once,** as `using` in Julia. A word could then change its meaning without an edit. The owner: a link "can point to a version so we spare the copy".
- **An edit moves a link itself** when it uses a new word of the other namespace and each used word still means the same thing. The move makes a new version of the own namespace. Without this rule, 18.5 % of the last 712 commits of ProjecturEd
  with code would need a command.
- **Rejected: a call that names a version of the function.** Each change of a function would then change each caller up to the start of the program.
- **Shown by:** nothing yet. Step 1 of the plan is a probe with the modules of ProjecturEd.

## 323. A call selects by the types in a tuple that only the run knows

**Built** ([TypeMatch.h](../../runtime/TypeMatch.h), [Machine.c](../../runtime/Machine.c), [TupleCheck.gl](../../compiler/TupleCheck.gl)). **The owner** said on 2026-12-30 "Yes, you can build that", to the question whether this can be built on a branch. The rules are those of
[part 6.2b](../../plan/pending/the-language-gets-the-values-of-julia.md#the-design-of-part-62), which the owner approved on 2026-12-23. The other points below are proposals of the assistant.

A tuple in the place of an open type has the type number of `Tuple` or of `NamedTuple`, and the types of its parts are in the value. The table of selections has the type numbers as its key. So with `value::Any`, the call `iterate(skipper, value)` could not select
`iterate(::Skipper, ::Tuple{Nothing,Any})`, and the edit refused it. Such refusals were 483 errors in the whole editor, and they blocked 13,175 of its 25,539 definitions.

- **It has two parts.** The edit takes each such call, and the run compares the types in the tuple when only they say which method wins. The first part alone would end the run at each such call.
- **The compiler decides which calls need the values** (`selects_by_parts`). A call needs them when a method has a tuple type at the place of a value of an open type, or a type parameter that another value decides too, as in `same(first::T, second::T) where {T}` and
  `f(pair::T, list::Vector{S}) where {S, T<:S}`. A type parameter whose limit takes no tuple, such as `T<:Real`, needs nothing. The code of such a
  call puts the address of each value behind the type numbers, and asks `select_by_parts` in place of `select_method`. Each other call has the same code as without this decision.
- **The first search sorts the methods of the block** for some type numbers: a method fits, does not fit, or needs the parts. When one method wins against each one that needs the parts, the row has this method, and later calls find it as each other method. Else the row has the entry
  `PARTS_DECIDE` and the methods that are left.
- **Each call of such a row compares the parts again** with the types of the methods that are left (`select_left_method`). The match reads a part from the value, and it makes no type and no row. So 10,000 lists of types leave nothing, as
  [decision 151](#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts) says.
- **Two methods without a winner,** such as `use(::Tuple{Int,Any})` and `use(::Tuple{Any,Int})` for `(1, 2)`, throw the `MethodError` of Julia.
- **It holds for each way to call:** a call with a name, a function or a struct as a value, an own operator, a keyword, `hasmethod`, `invoke`, and an own `setproperty!`. A function with methods that differ only in the types of tuples is now a value.
- **`use((value, 1))` selects in the run too.** The compiler knows only `Tuple{Any,Int}` there, so it gives the tuple to the call as a value of the type `Tuple`. This holds at each place that selects a
  method: also for `shape.size = (value, 1)`, `grid[(value, 1)]`, `grid[1] = (value, 1)`, `Crate{Int}((value, 1))`, and a list with `...`.
- **The record of a test has the methods that the parts can select,** in the name `methods use(Any)`, and not the types in the tuple. So the test runs again after each change of this list. This is more often than necessary, and never too seldom.
- **What still stops:** a type parameter whose value is a tuple in a tuple, when the body uses it as a type, as `T` in `first_type(pair::Tuple{T,Int}) where {T}` for `((1, 2), 3)`; and
  `hasmethod` and `invoke` with `typeof(pair)` for `pair = (value, 1)`, which the edit refuses. An argument `pair::Any` with the same tuple works.
- **Rejected: the number of the exact type of the tuple as the key.** Each list of types would then make a type and leave a row.
- **Rejected: a stop of the run without a comparison.** A program that the edit takes would then end at a call that Julia can do.
- **What it costs.** A call that can not meet such a tuple has the same machine code as without this decision. So has the whole compiler, with 4,335 codes, and a grid with an exact index `(row, column)`. In the library, 13 of 3,867 codes differ: the
  selections of `convert` and of `StepRange` for values of open types. A call that can meet a tuple also stores the addresses of its values. For a value that is no tuple, 30,000,000 calls of `same(first::T, second::T)` need 171 to 177 ms, and 169 to 176 ms without this
  decision, so this has no cost that can be measured. A call that compares the parts needs 240 to 260 ns for 3 methods, and 440 ns for `same(first::T, second::T)` with two tuples (2026-12-30, 10,000,000 calls each).
- **Shown by:** [TupleSelectionTest.jl](../../test/TupleSelectionTest.jl): each form of a call beside stock Julia, random methods with random tuples, 10,000 lists of types, and the kept results of tests in both servers; and the random comparison `type-parameters`.

## 324. A variable hides a thing of the program only in its block

**Built** in [Reader.gl](../../compiler/Reader.gl), [Use.gl](../../compiler/Use.gl) and [Checker.gl](../../compiler/Checker.gl). **The owner** agreed to the rule on 2026-12-30: "agree, way A". The way to build it is a proposal of the
assistant.

- **What it says:** a variable that only a loop or a part of a `try` has hides a constant, a function or a struct with its name in this block. Before the block and after it, the name means the thing of the program, as in Julia.

      const limit = 7
      function work()
          total = 0
          for limit in 1:3
              total += limit
          end
          return total + limit       # 13, with the constant
      end

- **Why:** stock Julia runs this program. A name such as `width` or `limit` is often a function of the program and the variable of a loop in the same method.
- **Each scope has its own variables in the reader and in the search for the uses.** They go away at the end of the scope. So both see at each place the variables that Julia sees there, and a scope of a namespace can use the same walk later
  ([decision 322](#322-a-name-belongs-to-a-namespace-and-each-definition-has-versions)).
- **A name that nothing has is an error of the check.** The reader does not know the things of the program, so it can not tell the constant `limit` from a mistake. The message stays `a path reads limit before it has a value`. The edit is accepted and blocks the method, as each other
  name without a thing does. An edit that defines `limit` later repairs it.
- **The text shows the number of the thing in the whole method** when a variable there has its name, as `limit₄₁` behind the loop. This is the rule for each variable of a definition, also for the argument of a closure.
- **Rejected: the rule that a name has one meaning in a method.** It refuses programs of Julia, and the error names a line that has no fault.
- **Rejected: the number only where a variable hides the name.** It needs a second search for the uses of each such method, and it takes the number away in the head of `change(::typeof(insert₄), insert)`, where it tells a person that the two names differ.
- **Shown by:** "a variable hides a thing with its name only in its block" in [ShortFormServerTest.jl](../../test/ShortFormServerTest.jl), `run_outside` in [BlockValueTest.jl](../../test/BlockValueTest.jl),
  `test_reader_takes_a_name_outside_of_the_block_of_its_variable_for_a_use` in [ReaderTest.gl](../../test/ReaderTest.gl) and `test_checker_finds_a_read_of_a_variable_outside_of_its_block` in [CheckerTest.gl](../../test/CheckerTest.gl).

## 325. A variable gets its first value in each part of a `try`

**Built** in [Reader.gl](../../compiler/Reader.gl). **The owner** agreed to the rule on 2026-12-30, first for a variable with a `local`: "Way A, as in Julia", and then for each variable: "Way A agreed". The way to build it is a
proposal of the assistant.

- **What it says:** a variable of a scope around a `try` has a value behind it when each path that goes on there gives it one. The `finally` runs on each path, so its value is enough. Else the `try` and the `catch` must both give
  one, and a part that never goes on counts as one that does.

      function find_size(items)
          local size
          try
              size = items[1]
          catch
              size = 0
          end
          return size          # no error
      end

- **Why:** stock Julia runs this program, and packages of Julia often have this form. No path reads the variable without a value, so the error was wrong.
- **The `catch` and the `finally` see the values of before the `try`,** because the `try` can stop before its first statement ends.
- **The reader joins the paths, as for an `if`.** The later phases do not change: `size = try … catch … end` becomes an assignment in each part, so they know a variable that gets its value there.
- **It needs [decision 324](#324-a-variable-hides-a-thing-of-the-program-only-in-its-block).** A name that only the parts of the `try` assign is a variable of each part, and the reader must not take it for one variable of the function.
- **Rejected: the rule only for a variable with a `local`.** The same program with an assignment on one path before the `try` would stay an error, and the message could not say why.
- **Rejected: the old error with a hint to `size = try … end`.** It gives one variable a value, and not two, and each text from a package of Julia needs a change by hand.
- **Shown by:** "a variable that gets its value in each part of a `try` has it behind the `try`, as in stock Julia" in [BlockValueTest.jl](../../test/BlockValueTest.jl) and `test_reader_checks_the_paths_through_a_try` in [ReaderTest.gl](../../test/ReaderTest.gl).

## 326. An edit is refused when its kept text gives another tree

**Built in [Thing.gl](../../compiler/Thing.gl).** The owner approved the check on 2026-12-30. The form is a proposal of the assistant.

```julia
function get_size(row::Row)
    return (row.parts)[1]       # when the store would keep a text with another meaning, the edit is refused and names this line
end
```

- **The store keeps a text and not a tree.** The reader makes a tree of the text that comes in, and the printer makes the kept text of this tree ([decision 40](#40-the-tree-alone-decides-how-the-code-looks)). The
  compiler reads only the kept text. A fault of the printer or of the reader for one form can so give a program that computes something else than its text says, with no message.
- **The check:** `set_definition_tree!` reads the printed text again, and compares the two trees. The kind and the name of each node, and the count of its children, must be the same. The places in the text can differ.
- **A text is read one time:** when the check passes, the thing keeps a key of 64 bits of the tree in memory (`compute_tree_key`). The check is left out only when the printed text is the kept one and the tree that comes in has
  this key. So a whole text, which has each definition of the program, reads only the changed ones again. The key says nothing about the printer: a changed line that the printer writes as the old one, by a fault, has another tree and so
  another key. Two different trees can have one key by chance, as each two values of 64 bits can. In this case, the edit is lost, and the program stays as it was. It gets no wrong meaning. A difference in only one number of a tree always
  gives another key.
- **The key is not in the store.** The process of an edit that wrote a program becomes the next holder ([decision 94](#94-a-holder-keeps-the-newest-program-of-a-branch)), so the keys stay. A new holder has none, and the first whole text
  there reads each definition again.
- **The limit:** the check compares two trees that the reader of Giulia made. So it does not find a text that the reader takes wrong in the same way both times. Only a comparison with another reader finds such a fault, as the kind
  `reader` of [comparison/](../../comparison/compare.jl) does with the parser of Julia.
- **The answer** is `a fault in Giulia: the text that the store would keep means something else than line 2 of get_size₄₁(Row); nothing has changed; report the line, and write it in another form`. The line is that of the innermost
  node that differs. A new definition has no name and no number yet, so the answer gives the line of the text that came in: `line 14 of the text that came in`.
- **The cost:** a `set --whole` of 10,000 functions after a change of one function needs 1,062 M instructions in place of 1,057 M, which is 0.5 % more, also when the text comes in another layout. The first one after the start
  of a holder needs 1,899 M in place of 1,496 M, which is 27 % more, because it reads each definition one time.
- **Rejected: only random comparisons with the parser of Julia.** They found faults of this group, but a program can always hold a form that they do not write. The check covers each form that a program really uses.
- **Rejected: the check for each definition of each edit.** A `set --whole` of 10,000 functions then needs 38 % more instructions.
- **Rejected: no check for a definition whose printed text is the kept one.** It is as cheap as the key, but it trusts the printer that the check is there to test, so a changed line can be lost.
- **Rejected: to compare the text that comes in with the kept text.** The kept text has the numbers of the things in the place of their names, so its lines can break at other places.
- **Rejected: a comparison of the texts.** The printer changes the spaces and the lines of nearly each text that comes in, so two texts that differ say nothing.
- **Shown by:** [BinderTest.gl](../../test/BinderTest.gl), which gives the binder a tree that no text can give; and the kinds `reader` and `printer` of [comparison/](../../comparison/compare.jl), whose random texts
  ([RandomMacro.jl](../../test/RandomMacro.jl)) hold a macro call, a block and a short form directly beside a bracket, a comma and an operator.

## 327. `Array{T,N}` is a struct that the compiler defines, and all its functions are in the library

**Built** on the branch `matrix-of-the-library`. **The owner** chose a matrix as a struct of the library on 2026-12-27, and approved the start of this step on 2026-12-30. The definition in the compiler is a proposal of the assistant, and it differs from the text that the owner approved on 2026-12-27. The design is in
[the plan](../../plan/pending/a-matrix-is-a-type-of-the-library.md#the-design-of-step-2).

- **What it says:** `struct Array{T,N} <: AbstractArray{T,N}` has the fields `items::Vector{T}`, column after column, and `size::NTuple{N,Int}`. `Matrix{T}` is a name for `Array{T,2}`, and `Array{T,1}` is `Vector{T}`. The compiler makes the definition of the struct, as it makes those of `IOBuffer` and of the exceptions.
  [library/matrix.gl](../../library/library/matrix.gl) has each function, also `Matrix{T}(undef, height, width)`.
- **Why the compiler has the struct:** `Vector{Int}` is `Array{Int,1}` in Julia, and `Vector` is a type of the language. So the compiler must know that a `Vector{Int}` is an `Array`, for `value isa Array`, for a method with `items::Array{T,N}` and for the type of a list with a vector and a matrix.
- **Rejected: the struct in the library, and only its name in the compiler.** The struct has four lines in both ways. But each rule for `Array` in the compiler and in the run process would first look for the thing of the library that has this name. And `value isa Array` would have no meaning in a program without the library.
- **Only the library makes an array from its fields,** with `new{T,2}(items, size)` in its methods of `Base.Array`. So `Matrix{Int}([1, 2], (1, 2))` is an error, as in Julia, and the count of the items fits the size. The struct has no default constructor, also in a program without the library.
- **`undef` is a value of the library,** `UndefInitializer()`, as in Julia. `Vector{T}(undef, count)` stays a form of the language.
- **`:` alone is the function `:`,** with the type `Colon`. So `matrix[:, 1]` is `getindex(matrix, :, 1)`, and a program can write a method with `rows::Colon`.
- **Not in this step:** a function that makes an array with three or more dimensions, and a list from a rule over a matrix, as `[x + 1 for x in matrix]`. The type `Array{Int,3}` is known. The list would be a `Vector` where Julia makes a matrix, so the compiler refuses it, and the run stops there when it alone knows the type.
- **Shown by:** the comparison of the calls with stock Julia in [MatrixLibraryTest.jl](../../test/MatrixLibraryTest.jl), [MatrixPlaceTest.jl](../../test/MatrixPlaceTest.jl) and [MatrixRandomTest.jl](../../test/MatrixRandomTest.jl).

## 328. A function in code for a macro keeps its written form

**Built** in [Note.gl](../../compiler/Note.gl) and [Printer.gl](../../compiler/Printer.gl). **The owner** decided on 2026-12-30 that code for a macro keeps the form that the person wrote: `->`, `function` or `do`. The rest is a proposal of the assistant.
[The rules of the macros](../package/compiler/language.md#macros) say it for a user.

- **The problem:** `show` and `save` write one closure in one form. They wrote `@m (function (x) … end) b` as `@m x -> … b`, and `map(x -> begin … end, a)` in a `quote` as `map(a) do x … end`. For Giulia, each of them is the same closure. But Julia gives a macro
  another tree for each form, so a macro that looks at the form does something else after a `save`.
- **The rule "one closure has one printed form" holds for all other code.** There, no macro sees the form.
- **A note beside the tree names the form,** as it does for a function with a name ([decision 241](#241-a-short-form-has-the-tree-of-the-long-one-and-a-note-keeps-it)). It is `->`, `begin`, `return`, `function` or `do`. The tree is the same for all of them, so an edit of the form alone compiles
  nothing. Code outside of a macro gets no such note, so its definitions need no more memory.
- **`begin` and `return` are forms of their own.** `x -> begin … end` has a block with many lines. `x -> return value` has a `return` in the tree of Julia, and `x -> value` has none.
- **`x -> return value` prints in parentheses,** because Julia reads `h(x -> return value, 1)` as a closure that returns a tuple.
- **`x -> @inbounds for … end` prints as `x -> begin @inbounds for … end end`,** with the same tree in Julia, because the reader takes no `for` behind a mark in parentheses.
- **A closure that the parser makes has no note:** the one of a rule such as `f(x) for x in items`, and the one of `@async value`. Their text is no function.
- **Rejected: one form for each closure also there, and a rule that says so.** A macro of an existing package could then stop to work after a `save`, with no message.
- **Rejected: the text of the call as the person wrote it.** A rename changes names in the call, and a merge joins two versions of it. Both work on the tree.
- **Shown by:** "a macro gets the tree of Julia for each form of a function, also from the printed text" in [WrittenCodeTest.jl](../../test/WrittenCodeTest.jl), `test_function_without_a_name_in_code_for_a_macro_keeps_its_form` in [MacroTest.gl](../../test/MacroTest.gl),
  `test_shown_forms_of_functions_change_nothing` in [MacroServerTest.gl](../../test/MacroServerTest.gl), and the comparison `printer`, which compares the form of each function in random texts with macros.

## 329. An order is a value with a plain name

**The owner** agreed on 2026-12-30 ("yes, Way 1"). [The plan](../../plan/done/an-order-is-a-value.md) has the steps.

- **What it says:** the library has the values of `Base.Order` of Julia: `Forward`, `Reverse`, `By`, `Lt`, `Perm` and the functions `lt`, `ord` and `ordtype`. The functions that sort and search take one as their keyword `order`. They compare two items only with
  `lt(order, a, b)`, so a program gives an order of its own with a type below `Ordering` and a method of `lt`.
- **The names are plain** until Giulia has [namespaces](#322-a-name-belongs-to-a-namespace-and-each-definition-has-versions). Then they move to `Base.Order`. Until then, a program with the library can not use them for its own things.
- **Why now:** 219 methods of DataFrames and the 17 packages below it need only these names, and 214 of them get a text in Giulia with them. No Julia source of the owner has an own `By`, `Lt`, `Perm`, `Forward`, `Reverse`, `ord` or `lt`.
- **The keywords of a sort go into one struct,** `KeywordOrder`, because the body of a method with keywords knows no exact type of their values. So only the calls of `by`, `lt` and an order of the program are open. A sort without `by`, `lt` and `order` gets the exact value `Forward` or
  `Reverse`. **Rejected:** the combined order as an open value. A sort then needs 3.8 times the instructions, and an executable with a sort is 174 kB larger.
- **Cost:** an executable with a sort or a search is 13 kB larger (3.3 %), because an order of the program can be each order. One with `sortperm` of a list of an open type is 4.5 % larger. The owner accepted both. The load of the library needs 1.8 % more, with the five small functions of the same branch (2026-12-30).
- **Rejected: wait for the namespaces.** The 219 methods would wait too, and the move of a name is a small step then.
- **Shown by:** [OrderValueTest.jl](../../test/OrderValueTest.jl) and [OrderKeywordTest.jl](../../test/OrderKeywordTest.jl).

## 330. A call that never comes back can stand in the place of a value

**Built. The owner** chose this way on 2026-12-30. The words "never comes back" have one meaning for a call whose method the compiler knows and for one that selects its method when the program runs.

```julia
function fail(text::String)
    throw(ArgumentError(text))
end
function find_first(values::Vector{Int})
    first = length(values) == 0 ? fail("the list is empty") : values[1]
    return first
end
```

- **What it says:** a function without a `return` never comes back when each of its paths ends with `error`, a `throw` or a loop without an end. The program can use a call of it as a value, and the call adds nothing to the type of the value. So `first` is an `Int`.
- **Why:** no path takes a value that does not exist, so the program is right, and stock Julia takes it. The older code of Julia has many such functions.
- **The rule for `return` stays.** A function that can come back without a value gives none, and a use of its result is an error ([decision 131](#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none)).
- **A call in a line of its own ends no path.** A function that only calls `fail` in a line of its own gives no value, and a use of its result is an error, where Julia takes it. The rule reads only the text of the one function, so an edit of `fail` can change the
  callers of `fail` and no function above them.
- **A closure follows the same rule.** So does the method of default values of a function that never comes back: it ends as the method that it selects.
- **A constant needs a value.** `const LIMIT = fail("no limit")` is an error, because the computation never comes back. Stock Julia can not load such a program.
- **An edit that lets such a function come back** gives an error at each use of its result, because the function then needs a `return`.
- **Rejected: a call of such a function is an error, and the program writes `throw(make_error(…))`.** Code of Julia then needs a change at each of these places.
- **Shown by:** [CallWithoutEndTest.jl](../../test/CallWithoutEndTest.jl), which compares each form of a use with stock Julia.

## 332. A program has the number of threads that Julia has

**The owner** chose it on 2026-12-30, with [the design of the threads](../../plan/pending/a-program-has-tasks-files-and-processes.md#24-threads-step-5). It is not built: a program has one thread.

- **What it says:** without an option, a program gets the threads of Julia, one of the pool `:default` and one of the pool `:interactive`. `--threads` changes the number. A test and an instance keep one thread.
- **Why:** a program that was written for Julia then behaves the same. The answers of `nthreads()` and `threadpooltids(pool)` decide where the editor runs a tool call.
- **The names are there before the threads.** `Threads.@spawn`, `threadid`, `nthreads`, `threadpool`, `threadpooltids`, `Atomic` and [a field with `@atomic`](../package/compiler/language.md#atomic-fields) give the answers of Julia with `--threads=1,0`. So a program needs no other text later.
- **`@atomic` is in the tree and no comment of it.** The struct says which of its fields are atomic, and each use has its order. The machine code for one thread is that of a plain field. The code for many threads needs both facts.
- **An update is a form of its own in the tree,** and no read and write of the field, because another task can write between those two.
- **An update takes a variable or a literal as its value.** Julia computes the value before it reads the field. The tree of an update has the read first, so a call there could let another task write between the two.
- **Rejected: `@atomic` as a mark that the compiler only keeps,** as `@inbounds`. Then a plain write of an atomic field would pass, and Julia refuses it.
- **Rejected: a hidden lock for a field of more than 8 bytes,** as Julia has it. No program of ours has such a field.
- **Shown by:** [ThreadTest.jl](../../test/ThreadTest.jl), against stock Julia.

## 333. A program gives a task to one thread with the lines of Julia

**The owner** chose it on 2026-12-30.

- **What it says:** `task.sticky = true` and `ccall(:jl_set_task_tid, Cint, (Any, Cint), task, number)` give a task that did not start to one thread. The run process calls no function of Julia for it: the compiler knows this one name, and makes the code itself.
- **Why:** the editor runs a tool call on a thread of its own, so that its window goes on. Julia has no public function for it.
- **A `ccall` of each other function without a library stays an error,** because the inside of Julia is no part of a program.
- **The number counts from 0 in this call, and from 1 in `threadid()`,** as in Julia. The answer is 1 when the thread exists. With one thread, only the number 0 gives 1.
- **Rejected: a function of Giulia in its place,** which the converter writes. The converter would then need one more replacement.
- **Shown by:** [ThreadTest.jl](../../test/ThreadTest.jl), against stock Julia.

## 334. A merge follows the uses through what both programs have

**Built** in [QueryPart.gl](../../server/QueryPart.gl) and [MergeReport.gl](../../server/MergeReport.gl). **The owner** chose the way on 2026-12-30. The section
[What a definition of both programs reaches](../package/compiler/program.md#what-a-definition-of-both-programs-reaches) describes it. It adds to [decision 149](#149-a-small-merge-says-what-it-leaves-out).

- **What it says:** `giulia merge … --only test_a --with-used` also brings the methods that the test reaches through a function that the target has already. Without `--with-used`, the answer names them under `missing`.
- **Why:** the target has `order(a, b)` with the call `isless(a, b)`, and only the source has `isless(Own, Own)`. The merge brought the test and the struct, and its answer named no error. The test then failed, or it gave another result without a
  message, because the `==` of the language took the place of an own `==`. In 26 of 32 programs of this kind, the test had another result after the merge. Now it has the same one in all 32.
- **A method waits for the types of its arguments.** A call with values of any type can select each method of a function. Without this rule, one test with `order` would bring each own `isless` of the source with its struct.
- **The search goes over the source.** When the target has another version of a function on the way, the search still follows the version of the source.
- **It runs only when it can find something:** when the source has a method of a function or of a type of the target, or a definition that a text of the target names, and the target does not have it.
- **Rejected: the whole search of `--reached-by`.** It is right for a question, where one definition too many makes the answer longer. A merge would bring definitions that the test never uses.
- **Rejected: a special rule for a function of the language as a value,** as in `sort(items; lt = isless)`. It repairs only one form of the fault.
- **Price:** a method can come that the test never calls, when the search reaches its types in another place. The answer lists it.
- **Shown by:** [ReachedMethodMergeTest.jl](../../test/ReachedMethodMergeTest.jl), whose programs also have a method that must stay away, and the comparison `small-merges`, whose model follows the uses in the same way.

## 335. A type that only the run knows is a function

Step 4.5 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#the-design-of-step-45-a-type-is-a-function). **The owner** agreed on 2026-12-30 that the run selects the constructor by the type and
its arguments, as it selects a method, and approved the build on a branch on the same day. The points below are choices of the assistant.

```julia
function make_item(type::Type{<:Item}, value)::Item
    return type(value)
end
make_item(Label, "a")
```

- **A type has the entries of a function with a name** ([decision 142](#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)): one for each count of values that its own constructors and its default one take, one for `...`, and one for keywords
  ([decision 287](#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names)). So the choice of the constructor, its exceptions and the change of a value have no rule of their own.
- **The entries stand in a block of their own, `calls Label`,** and the run process finds it at the first call. **Rejected:** a list of calls in the description of the struct, as a function has it. Each program that holds a `Label` in an open place would then need all constructors of
  `Label`, although few programs call a type that is a value.
- **A program without such a call stays as it is.** With one, it has the constructors of the types that can come: the types in the text as values, and each type with a description in the file when a code
  takes the type of a value that only the run knows, such as `typeof(x)`, or asks a question such as `supertype(T)`.
- **The result has the type `Any`,** because a constructor of Julia can give each value. `type(value)::Item` makes it exact again. **Rejected:** a result from all constructors of all types below `Item`, because each new type below `Item` would check each such call again.
- **A list, `type(values...)`, has a branch for each count of values up to 12.** The call of a function in a variable has the same branches. A longer list ends the run. **Rejected:** one entry that takes a list of each length. Each function that is a value would then need a second code
  of its call, and no program of ours gives such a call more than 12 values.
- **`kind{V}` with a type in the variable `kind` is a question to the run process,** as `typeof(x)` and `supertype(T)` are. The answer is a type, so `kind{V}(value)` and `value isa kind{V}` need no form of their own.
- **Rejected: a function with one branch for each type, which the converter writes.** It is the text of the program that changes, and a new type changes this function too.
- **Shown by:** `test/CalledTypeTest.jl`, whose calls have the results and the exceptions of stock Julia, `test/CalledTypeServerTest.jl` for the edit of a constructor, the programs with a called type in `test/ExecutableSlotsTest.jl`, and the random calls of `compare_called_types`.

## 336. A read of a field gives `Any` when a tuple can be the value

**Built** in `get_field_read_type` of [Checker.gl](../../compiler/Checker.gl) by part 2 of section 20 of the plan
[a-field-is-found-by-its-name.md](../../plan/pending/a-field-is-found-by-its-name.md#20-the-design-of-a-part-of-a-tuple-with-names). **The owner** decided it on 2026-12-30: the type is always `Any`, as in Julia, when the type of the value is not
known. His answer is about a value that a program reads. The points about a write and about the abstract types are proposals of the assistant.

```julia
struct Label
    size::Int
end
get_size(layout) = layout.size
get_size(Label(4))             # 4
get_size((size = "text",))     # "text". With the type `Int` for the use, the run would end here.
```

- **Why:** a part of a tuple with names can have each type. With the type of the fields, the code of the read could not take a part of another type, and Julia can.
- **The type does not depend on the other structs of the program.** A new struct with a field `size`, and the first struct with an own `getproperty`, do not change it.
- **A value whose type leaves no place for a tuple keeps its rule.** With `item::Item`, for an abstract type `Item` of the program, `item.width` has the type of the fields `width` of the structs below `Item`.
- **A write `item.size = 3` keeps the type of the fields,** because no tuple can change: each write that succeeds goes into a struct. So the code changes the new value into the type of the field, and the edit still finds `item.size = "a"` when each field
  `size` is an `Int`. With `Any`, the run process has to change the value, and it can not change `(value = 1,)` into `@NamedTuple{value}`: a program that runs before would end.
- **Cost:** the run selects each operation with the result of a read. One round of a loop with `total = total + item.size + 1` needs 13 ns in place of 2.2 ns (stock Julia: 36 ns). With `item.size::Int` it needs 9 ns, because the read still makes a box, and with
  `item::Item` 2.2 ns, as before. A part of a tuple needs a box, so the read can take memory, and a method with `declares(!makes)` needs `item::Item` too.
- **Cost of a report:** the report of a failed test writes the code of a traced run again each time, and `read(item)::Int` needs a type test there now. So the report with 100 such reads counts 9.6 % more instructions, and its time stays at 62 ms.
  The owner accepted it on 2026-12-30. **Rejected:** one helper for the type test, which makes the text shorter. It changes the text of all code with such a test, and it is not expected to bring the report under 2 %.
- **A condition with a calculation is refused,** such as `requires(item.size * 2 < 10)` with an open `item`, and so is such a calculation in a method with `keeps(!writes)`. The type of the fields was no proof there: the value can be a tuple whose part has an own
  `*` that changes something. `item::Item`, `item.size::Int` and `item isa Item &&` are the ways out. No condition of the compiler, of the server or of the library needed a change.
- **A place that needs a type that the compiler knows is refused too,** such as `Vector{Int}(undef, item.size)`, `parse(Int, item.name)`, the default value `count::Int = item.size`, and a test or a start function that gives such a field. A method such as
  `Base.length(a::Own)` with `length(a.part.items)` needs a written result type, because the run can select this method for the open part. **The owner** accepted these refusals on 2026-12-30. With the type of the fields, such a program was right only until some struct got a field
  `size` of another type. Each error names what to write, and a test takes this way out for each of these texts.
- **Rejected: the type of the fields, as [decision 164](#164-a-tuple-with-names-has-the-type-of-julia) had it,** "because a tuple is rare there and a field of a struct is not". The run then ends for a tuple with a part of another type, where Julia gives a value.
- **Shown by:** "a use takes a part of each type, also when all fields with the name have one type" and "a read gives `Any` when a tuple with names can be the value, and else the type of the fields" and
  "a write into a value of the type `Any` has the type of the fields" and "the error of a value of an open type names a way out that works" in [OpenPartTest.jl](../../test/OpenPartTest.jl).

## 340. A field that no struct has gets a warning when a tuple can have it

**Built** in `find_open_use_type!` of [Checker.gl](../../compiler/Checker.gl) by part 3 of section 20 of the plan
[a-field-is-found-by-its-name.md](../../plan/pending/a-field-is-found-by-its-name.md#20-the-design-of-a-part-of-a-tuple-with-names). **The owner** decided it on 2026-12-30: a warning in place of an error. The points about a union and about a write are proposals of the
assistant.

```julia
get_children(iomap) = iomap.child_iomaps
get_children((child_iomaps = ["a", "b"],))    # right, and no struct has the field
get_width(label) = label.widht                # a wrong name: a warning at the edit, and a `FieldError` in the run
```

- **What it says:** the edit takes a use of a field that no struct of the program has, when its object can have each type. The use has the type `Any`, and the definition gets a warning with the line and the name of the field.
- **Why:** the first function is right, and Julia runs it. The edit can not know which tuples come later, for example from a test that does not exist yet.
- **The order of the edits does not matter.** The struct with the field can come after the function that uses it. Then the warning goes away.
- **An own `getproperty` that takes each name** gives such a use no warning, because the method can give a value for the name.
- **A union names what the value can be.** With `Union{Label,@NamedTuple{width::Int}}` or `Union{Nothing,NamedTuple}`, a use of `width` is right and gets no warning. With `Union{Label,Point}`, no value has it, so the use has an error.
- **A write has the same rule as a read,** although no tuple can change. It is right as soon as a struct with the field comes.
- **Price:** a wrong name is no error of the edit any more. An agent sees the warning in the answer of its edit.
- **Rejected: an error, but not when a tuple in the text of the program has the name.** The function is then refused until this text comes, and each edit has to keep a list of the names in all tuples.
- **Rejected for now: the nearest name of a field in the warning.** The store has no list of all names of fields, and the server loads a thing of a program only when it needs it. No other message about a missing name has it.
- **Shown by:** "a field that no struct has gets a warning, and a tuple can have it" in [OpenPartTest.jl](../../test/OpenPartTest.jl) beside stock Julia, and `test_checker_warns_about_a_field_that_no_struct_has` in [CheckerTest.gl](../../test/CheckerTest.gl).

## 341. A name of a field in a loop is a symbol or a number

**Built in [FieldName.gl](../../compiler/FieldName.gl), [FieldNumber.gl](../../compiler/FieldNumber.gl) and [OpenProperty.gl](../../compiler/OpenProperty.gl).** **The owner, 2026-12-30.** In `for name in fieldnames(typeof(item))` with an `item` of no known type,
`name` has the type `Union{Int,Symbol}`, as in Julia. This changes a part of the answer of 2026-12-23 in [decision 54](#54-a-field-as-a-value-is-its-name), which gave the loop only symbols.

- **Why:** `item` can be a tuple, whose names are numbers. The run ended there, and no `catch` took the end. A program had to give the names to a variable first, which no Julia program does.
- **Each function that finds a field or a property takes such a name:** `getfield`, `setfield!`, `isdefined`, `hasfield`, `fieldtype`, `getproperty`, `setproperty!` and `hasproperty`. For another value than a name, the call throws the exception of Julia.
  Four of them throw a `MethodError` there and no `TypeError`, because Julia writes the type `Symbol` at the argument.
- **The call has the type `Tuple{Vararg{Union{Int,Symbol}}}`,** and the loop has no rule of its own. This is a choice of the assistant. Julia finds the union of a tuple of numbers and a tuple of symbols, which the language does not have.
- **Where the compiler knows the type of `item`, nothing changes:** each name is a `Symbol` or an `Int`. So an exact code of a method has the time of before.
- **The price:** a loop over the 3 fields of an open struct takes 3,466 instructions with an open name, and 2,606 with a name that is only a symbol. With the names in a variable before the loop, it was 3,817 and is 3,463.
- **A place changes each part of a tuple,** as `convert` of Julia does: `push!(rows, (name = name, size = 1))` with such a `name` and with rows of the type `@NamedTuple{name::Symbol,size::Float64}`. This is a choice of the
  assistant. Without it, no loop can put its `name` into such a row, because a `Union{Int,Symbol}` is no `Symbol`. The code does it part by part (`changes_parts` in
  [Subtype.gl](../../compiler/Subtype.gl)). The rejected way is a method of the library for each count of parts: it can not take a tuple with names.
- **Shown by:** [OpenNameTest.jl](../../test/OpenNameTest.jl) with stock Julia: each function with each kind of name and of value.

## 343. A loop over an array holds a copy of the read and of the write of an item

**Built** on the branch `matrix-of-the-library`. **The owner** approved it on 2026-12-30, as the second exception to [decision 18](#18-a-small-function-is-copied-into-its-callers).

- **What it says:** a caller copies a `getindex` or a `setindex!` with at most 64 nodes when its first argument is an array and each index is an `Int`, as in `matrix[row, column]`, `flags[index]` and `view[index] = item`. An array is a value of a type below `AbstractArray`, also of an own type. The limit is 20 nodes for each other function.
- **Why:** such a method tests each index before it reads the item, so it has more than 20 nodes: the read of a `Matrix` has 51. Without the copy, each item of a loop needs a call through the table, and LLVM can not take the tests out of the loop. The time for one item, on a computer with other work:

  | Loop | Limit 20 | Limit 64 | Stock Julia |
  | --- | --- | --- | --- |
  | the sum of a `Matrix{Float64}` | 4.4 ns | 0.5 to 1.0 ns | 0.41 ns |
  | the write into a `Matrix{Float64}` | 5.1 ns | 0.4 to 1.1 ns | 0.07 ns |
  | the read of a `BitVector` | 1.4 to 1.6 ns | 0.3 ns | 0.24 ns |

- **Cost:** an executable with one loop over a matrix has 653,409 bytes, 7,104 more than without the copy (1.1 %). Each more loop adds about 250 bytes to this difference, so an executable with 100 loops is 4.5 % larger. The compiler has few such methods: its file has 448 bytes more, and a round has 0.04 % more instructions.
- **Rejected: a higher limit for each function.** Decision 18 has the measure: with 40 nodes, the code of the reader is 1.5 times as large.
- **Rejected: a copy that also holds the small functions that it calls.** It gave almost no more speed. In place of this, the write has two methods: one takes an item of the type of the array and calls nothing, and the other one takes each other item.
- **An own array** gets the copy too. So a new body of its `getindex` compiles each function that reads an item with an `Int` for each index, when the body has at most 64 nodes. `@noinline` before the method stops this.
- **The setting `copy limit`** of the compiler replaces both numbers.
- **Shown by:** the test of the copies in [MatrixLibraryTest.jl](../../test/MatrixLibraryTest.jl).

## 344. A test that makes types with very long names runs again

**Built** ([MadeType.h](../../runtime/MadeType.h), [TestRun.c](../../runtime/TestRun.c)). **The owner** said on 2026-12-30 "I agree with way A", to the question whether the server keeps no result when the run of a test made type names of more than 256 KB in total.

The name of `Two{T,T}` is two times as long as that of `T`. A test that puts such a value into itself 19 times makes names of 12 MB. The server keeps the types that a test made in the record of the test, and it describes each of them again at each request that asks whether
the result still holds. For this test, the first edit needed 52 s, and each later `test` 43 to 60 s, also after an edit that has nothing to do with the test.

- **The run process gives no record** when the names of the made types have more than 262,144 bytes together (`KEPT_NAME_LIMIT`). A result without a record holds for one run, as for a run whose record can not name a selection.
- **The answer names each test that runs again although the program ended it**, in the field `runs_again`, with a reason: `{"test": "test_long()", "reason": "its types have names of more than 256 KB"}`. The two other reasons are a full stack, and a type that the record can
  not name. The answers of `test` and of an edit have the field only when there is such a test. A test that ended at a limit or in a crash is not there, because `problems` says how it ended. **The owner** said on 2026-12-30 "I agree, way 1", to the question whether the answer names
  these tests with the reason. The question named the long names and the full stack; the third reason is an addition of the assistant, so that no such test is without a reason.
- **What it gives:** the first edit of the test above needs 0.13 s, and each later `test` 0.06 s (2026-12-30).
- **What it costs:** such a test runs at each request. The result of a test just under the limit stays, and its types still need about 0.8 s at each request.
- **Rejected: the store keeps each description.** The first edit then still needs 52 s, and the store grows by some hundred MB.
- **Rejected: a lower limit for the names of one run.** Giulia then stops programs that run today, and some seconds for each request stay.
- **Rejected: only the guide names the reasons.** An agent then sees a test in `ran` at each request, and nothing in the answer says why.
- **Shown by:** "a result stays when its run makes types whose names have 256 KB, and with longer names the test runs again" in [GeneralAnswerServerTest.jl](../../test/GeneralAnswerServerTest.jl), in both servers, with names of 261,969 and 278,338 bytes.

## 346. A program that changes itself keeps one table, and an old closure stays in its version

**Built** on a branch ([ProgramChange.gl](../../parser/ProgramChange.gl), [ProgramVersion.gl](../../parser/ProgramVersion.gl), [program-change.md](../package/parser/program-change.md)). **The owner** asked on 2026-12-30: "in a typical case only one version is enough
on the memory of the program table because it's always possible to switch back using the store, right?" Before, the owner said "Yes" to the rule that an old closure stays completely in its old version, and "I want to keep replacing the program version simple".

- **The process has one table of functions,** and it keeps its address. A change writes the entries that differ, in one moment and between two calls. A change back is a normal change.
- **A second table comes only for a version that leaves an old closure behind,** because this closure can run at each moment. All that it calls comes from this table.
- **A version has only its differences** from the version that it was compared with. So its memory grows with the edit: 50 edits of the complete ProjecturEd need about 9 MB.
- **The machine code and the values of the constants stay in the process,** because the store has the text of a version and not its data.
- **A change that does not fit is refused** and names the reason: a function that waits with other code, a struct with other fields, a scoped value of another type.
- **Rejected: an old closure runs the new code** when its variables still fit. The rule would depend on a detail that nobody sees in the text.
- **Rejected: the lists of all versions stay in memory.** They would need up to 54 MB for each version of the complete ProjecturEd (computed).
- **Shown by:** [ChangeChecks.gl](../../test/ChangeChecks.gl) and the comparison `program-changes` of [run-comparisons.jl](../../test/run-comparisons.jl).

## 347. A program with the compiler has a list of what its code read

**Built** on a branch ([BuildReaders.gl](../../server/BuildReaders.gl), [Collect.gl](../../server/Collect.gl)). **The owner** said on 2026-12-30 "I agree, it's way A", to the question how an edit inside of a program finds the code that it changes.

`draw(shape::Shape)` calls `get_size(shape)`. The code of this call in an executable holds a copy of the small method `get_size(circle::Circle)`, so an edit of the method changes that code too. Only a build needs this code. The store keeps it as a record without a state
([decision 292](#292-a-build-keeps-its-answers-as-records)), and nothing led from the method to it. Now the build of a program with the compiler writes the table `build_readers`: which question each of these answers read.

- **An edit in the server never reads the table,** so its work stays the same. The build of a program without the compiler writes no row.
- **A build writes the rows of all its answers,** also of one whose record another build wrote. The rows that are there stay.
- **`collect` keeps the records and the rows of the last build of each file with the compiler.** Without them, a program that runs would find no code to change at its next edit.
- **A build without the rows says so** in the column `has_readers` of its row in `builds` (a proposal of the assistant). This is a build at another safety level than the process, which writes no record, or a build beside
  a `collect`. The edit inside of a program refuses such a program, and its text says what the person can do: build the program again, at the safety level of the process and without a `collect` at the same time.
- **The table also says which closures a code holds** (a proposal of the assistant; step 2 of [the plan](../../plan/pending/a-program-changes-itself.md#6-the-steps) asks for such a list). A changed closure gets another number in the process, because an old closure stays in its
  old version. So each code that holds the number changes too. In the editor, 8,933 codes hold a closure of another function, and only 393 of them read a question about it, so the reads alone do not find them. There are 24,959 such rows, about 0.4 MB. A closure
  has 3 codes in the median and 40 at most. A build reads the slots of all its codes for these rows: 0.5 s for 161,179 codes, measured in Giulia.
- **Rejected: a closure keeps its number when its code changes.** No code would change then, but an old closure would run the new code.
- **Cost, for the text of the editor:** 163,066 answers with 1,656,079 reads, which need 26.1 MB, 1.7 % of the store. A build with the compiler needs about 1.3 s more (computed with SQLite from Python). `collect` keeps 62 MB more for each such file.
- **Rejected: each program makes the list in its memory** at its first edit. Each process then needs at least 13 MB more, and reads all records.
- **Rejected: an edit compares the code of all functions,** as a build does. This needs 8.0 s for the editor.
- **Shown by:** "the store knows what the code of a program with an own store read" in [OwnStoreTest.jl](../../test/OwnStoreTest.jl).

## 348. The key `:compact` makes the text of a float short

**Built** ([FloatText.c](../../runtime/FloatText.c), [LanguagePrint.gl](../../compiler/LanguagePrint.gl), [Checker.gl](../../compiler/Checker.gl)). **The owner** said on 2026-12-30 "Yes", to the question whether a float has at most 6 digits when the output asks for `:compact`, as in Julia.
The design is a proposal of the assistant.

Before, only an own `show` could read the key, and `print(IOContext(io, :compact => true), 1.23456789)` wrote all the digits. A table of DataFrames asks for the key in each cell.

- **The text is that of Julia:** at most 6 digits for a `Float64` and a `Float32` in `print` and in `show`, and no `f0` in the `show` of a `Float32`. The last digit follows the rule of Julia 1.14.0-rc2: an older Julia gives `8.02273e16` for `8.022725e16`, and the new one `8.02272e16`. Each kind of value gives the key to its parts, and none sets it.
- **Only an output that can have keys is asked.** A float that goes to an `IOBuffer`, to the standard output or into a text has the same code as without this decision. A `print` with many values asks one time.
- **The runtime makes the digits short,** between the search for the shortest digits and their text. One function writes each float, so the print of an exception and the comparison of the tests also use it.
- **Rejected: a rule in the library,** as `show(io, value)` with `round(value; sigdigits = 6)`. The digits of Julia come from the shortest digits and not from the value, so some texts would differ in the last digit.
- **Rejected: a refusal of the key.** A package that sets it would then need a change.
- **Not a part of it:** the key also decides in Julia whether the name of a function has its module, and Julia throws a `TypeError` for a key whose value is no `Bool`.
- **Shown by:** [CompactPrintTest.jl](../../test/CompactPrintTest.jl) with each kind of value and with random floats, and the random comparison `prints`, both beside stock Julia.

## 349. An edit from inside of a program goes into a branch that its agent can name

**Built** on a branch ([ProgramEdit.gl](../../parser/ProgramEdit.gl), [program-edit.md](../package/parser/program-edit.md)). **The owner** said on 2026-12-30 "The agent can give a name, if not than option A is fine", to the question which name the
branch of a program gets. Option A is the name of the file with a number.

- **`edit_program(text; branch = "gradient")` makes the branch `gradient`.** Without a name, the edit goes on in the branch of the file ([decision 373](#373-without-a-name-an-edit-goes-on-in-the-branch-that-the-file-came-from)), and a
  new branch is `editor-1` for the file `editor`, or `editor-2` when there is an `editor-1`.
- **A name that a branch has already is refused** (a proposal of the assistant). The process would else add its versions to the work of somebody else because of a wrong name.
- **The name counts for the first edit** (a proposal of the assistant). A later edit with another name is refused, and the text names the branch of the program. An edit with the same name is good, so an agent can give the name each time.
- **Rejected: the process gives a random name.** Nobody can say then which program a branch belongs to.
- **Shown by:** "the branch of a program" in [ProgramEditTest.jl](../../test/ProgramEditTest.jl).

## 350. Only the element changes a variable of a list, and only the last one

**Built** in `refuse_changed_items!` of [Parser.gl](../../compiler/Parser.gl) by the repair of fault 423 in the plan
[a-closure-gives-a-variable-its-first-value.md](../../plan/pending/a-closure-gives-a-variable-its-first-value.md). **The owner** said "Agreed" on 2026-12-30, to the question whether the edit refuses such a list with a clear message.

```julia
[(k = i; i = 9; k) for i in 1:2 for j in 1:2]     # Julia: 1 1 2 2. Refused: `i` is not the last variable.
[i for i in 1:2 if (i = i + 5; true)]             # Julia: 1 2. Refused: a test changes `i`.
[(i = i + 1; i) for i in 1:2]                     # 2 3, as in Julia
```

- **The rule holds for each list:** `[…]`, `Int[…]`, and a rule without brackets as in `sum(… for …)` and `Dict(… for …)`. It also holds for a new value that a closure in the element or in a test gives, and for `catch i`.
- **The message names the variable and the way out:** `give the new value of i another name`, as in `(next = i + 1; next + j)`.
- **Why:** Julia gives each variable of a list its value again for the next element, and a test there is a function of its own. The compiler makes loops of a list, and there a changed variable keeps its new value. The first two lists gave `1 9 2 9` and
  `6 7`, with no message.
- **The values of a later loop can change a variable of an earlier one,** as in `[i + j for i in 1:2 for j in (i = i + 5; 1:2)]`. Julia computes them one time for each value of `i`, and so does the loop.
- **Price:** the rule also refuses three forms that gave the right value: a test behind the last loop that changes a variable of an earlier one, and a test of a rule without brackets that changes its variable, in a call and in a `Dict`. With one rule for
  all lists, a program keeps its meaning when its brackets come or go.
- **Nobody needs these forms.** No list of the packages (15,623), of ProjecturEd (1,938), of two other programs (97), and of the library of Julia (1,143) changes one of its variables. Of 774 lists in the tests of Julia, four do.
- **Rejected: the result of Julia.** The compiler then makes a copy of each changed variable, for the element and for each test. The estimate is 60 to 100 lines, for forms that no program has.
- **Shown by:** `test_reader_refuses_a_new_value_for_a_variable_of_a_list_in_another_place` and the test before it in [ReaderTest.gl](../../test/ReaderTest.gl), and beside stock Julia `run_changes` in [ListRuleTest.jl](../../test/ListRuleTest.jl) and six
  calls in [GeneratorUse.jl](../../test/GeneratorUse.jl).

## 353. A joined list is a call of the library, and `promote_type` is a function of the language

**Built** ([Parser.gl](../../compiler/Parser.gl), [TypeQuestion.gl](../../compiler/TypeQuestion.gl), `array.gl` of the library). The coordinator of the sessions gave the work in the night of 2026-12-31. The design is a proposal of the assistant.

`[a; b]` stands 38 times in the editor and 791 times in the packages. The library had a `vcat` for two to four lists, but only when the items of one list could hold those of the other: `vcat([1], 2.5)` had no method.

```julia
[[1, 2]; 3.5]          # vcat([1, 2], 3.5): a Vector{Float64}
Any[first; rest]       # typed_vcat(Any, first, rest)
promote_type(S, T)     # the type of the items of `[x, y]`
```

- **The parser makes the call,** as Julia does. So an own method of `vcat` works for the brackets, and the check, the machine code and an instance need nothing new for the form. A note of the store keeps the text with the brackets.
- **`vcat` and `typed_vcat` have one name in each program,** `Base.vcat` and `Base.typed_vcat`, and the library has their methods. In a store, each other function of the library has a number in its name. The brackets have no place for this number, so the text of
  the store would mean another function than its tree. For the check and for the machine code, both are functions as each one of a program: they take an argument for a type, and a list whose count only the run knows.
- **`promote_type` is a question about types,** as `supertype` is. Its answer is the rule of `[a, b]` ([285](#285-the-array-and-the-variable-whose-values-have-two-types)): the compiler gives it for types that it knows, and the function of the run
  that finds the type of `[a, b]` gives it for each other type. One rule stands in one place, and a test compares both answers with stock Julia for 1,800 pairs of types.
- **A call with a `promote_type(S, T)` that the compiler knows selects a method as a type in the text does.** So `typed_vcat(promote_type(Q, R), first, second)` runs the exact code for the type of the items, and a caller of `[items; 3]` knows `Vector{Int}`.
- **The methods for one to four parts have the exact type, and the one for more parts an open type.** A call with many parts in a tuple has no type parameter for each part. No use in the editor has more than four parts.
- **Rejected: a node of its own in the tree.** Each step of the compiler then needs a case for it, and a macro still sees no expression of Julia.
- **Rejected: more methods in the library, one for each pair of types.** A method can not name the type for an `Int` and a `Float64`, so numbers of two types stay without a list.
- **Price:** in the code for a macro, `[a; b]` is a call of `vcat`, where Julia has the expression `:vcat`.
- **Shown by:** [JoinedListTest.jl](../../test/JoinedListTest.jl) with random parts of known and of open types beside stock Julia, [JoinedValueTest.jl](../../test/JoinedValueTest.jl) with the types before the brackets, [JoinedPlaceTest.jl](../../test/JoinedPlaceTest.jl) with the places in a program, the pairs of types in [TypeQuestionTest.jl](../../test/TypeQuestionTest.jl), and 10,644 forms of the text in
  [ReaderComparisonTest.jl](../../test/ReaderComparisonTest.jl).

## 354. A computed first value of a scoped value is the value of a constant

**Built** ([ScopedValue.gl](../../compiler/ScopedValue.gl), [Parser.gl](../../compiler/Parser.gl)). **A proposal of the assistant,** in the rule of the owner that the language has the forms of Julia. The library `Test` of Julia has this line:

```julia
const CURRENT_TESTSET = ScopedValue{AbstractTestSet}(FallbackTestSet())
```

Before, the first value was a literal or `nothing`, so each scoped value of a struct needed `Union{Nothing, …}` and a test at each read.

- **The first value is that of a constant** ([decision 266](#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it)). The compiler makes the slot `value CURRENT_TESTSET()` from the definition, as for `const WHITE = make_color(255, 255, 255)`,
  and the method `first CURRENT_TESTSET()` returns its value. So the reads, the `with`, the facts, the record of a test, an update of an instance and an executable need no new rule.
- **The definition has the form of a computed constant,** and the empty list of its arguments has the name `ScopedValue`. A scoped value with a literal keeps its form and its code.
- **The rules are those of a constant.** The program computes the value at the first read outside of each `with`, and its computation has no effect outside of the program and gives the same result each time. So it can not read a scoped value.
- **Nothing can write into the first value,** and such a write ends the run. So [decision 48](#48-scoped-values-and-no-other-global-state) holds: a program has no state that no argument shows. The value of a `with` can change, as before.
- **A literal changes into the written type when it is a number,** as `convert` of Julia does: `ScopedValue{Float64}(1)` has the first value `1.0`. A literal for which a method of `convert` is necessary stays an error, because the program would call the method at each read.
- **What differs from stock Julia:** Julia computes the first value when it loads the definition, and keeps a change of it for all later reads. There, `ScopedValue(pick())` has the type of the value, and here the type that the compiler finds for `pick()`.
- **Rejected: the method `first CURRENT_TESTSET()` computes the value at each read.** Two reads then give two objects, and each read pays for the computation.
- **Rejected: one object for each run that a program can change,** as Julia has it. A method can then leave something for a later call, and no argument and no `with` shows it.
- **Shown by:** "a computed first value" in [ScopedValueTest.jl](../../test/ScopedValueTest.jl) beside stock Julia, "both servers know a computed first value" and "a program that runs, an instance and an executable have a computed first value" in
  [ScopedValueServerTest.jl](../../test/ScopedValueServerTest.jl), and the comparison `scopes`.

## 355. A closure with `...` has the entry of a function with `...`

**Built** in [Closure.gl](../../compiler/Closure.gl), [ClosureCheck.gl](../../compiler/ClosureCheck.gl) and [SelectionCode.gl](../../compiler/SelectionCode.gl) by the plan
[a-closure-takes-any-number-of-values.md](../../plan/pending/a-closure-takes-any-number-of-values.md). The points are choices of the assistant.

```julia
report = (first, rest...) -> (first, length(rest))
report(1, 2, 3)                # (1, 2)
join_all(title, texts::String...) = (title, texts)
```

- **The slot of the code ends with `Vararg`,** as `Closure {1, f(Int)}(Any, Vararg{Any})`, and the code gets the last values as one tuple. A method with `...` has the same form.
- **The call of a closure that the compiler knows gives the tuple itself,** so `report(1, 2, 3)` calls the one code with `1` and `(2, 3)`. A method with `...` has a made method for each count of values, and a closure needs none.
- **A call whose closure only the run knows finds the entry for each other count** in the description of the closure ([decision 142](#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)). This entry tests the count and the types, makes the tuple and
  calls the code. The run process reads the mark of the entry, and not the kind of the value, so it needed no new rule.
- **With keywords, the one entry for them stays** ([decision 287](#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names)). It takes each count from the number of the written arguments on.
- **The code for a call that leaves out a default value gets an empty tuple** for the argument with `...`, because no value is left for it.
- **Rejected: a struct with a method for its call, which the reader makes.** The closure would then be no `Function`, its errors would name a thing that is not in the text, and the call of a known closure would lose the types of its values.
- **Rejected: a code for each count.** The compiler does not know the counts of the calls that the run selects.
- **Shown by:** [ListClosureTest.jl](../../test/ListClosureTest.jl), whose calls have the results and the exceptions of stock Julia, and the random calls of [KeywordListComparison.jl](../../test/KeywordListComparison.jl).

## 357. A primitive type is a struct with hidden bits

**Built in [Parser.gl](../../compiler/Parser.gl), [Layout.gl](../../compiler/Layout.gl), [Checker.gl](../../compiler/Checker.gl) and [Runtime.h](../../runtime/Runtime.h).** This is a choice of the assistant. The owner said on 2026-12-31 that the
conversion of ProjecturEd comes first, and its package JuliaSyntax has such a type.

`primitive type Kind 16 end` is a type of Julia whose value is only a number of bits. A value of it is a struct that can not change with one hidden field: the number without a sign that has these bits.

- **Why:** a struct with one `UInt16` has the size and the place of a `UInt16`. Each part of the compiler and of the run process that takes a struct takes the new type too: `===`, `hash`, arrays, unions, boxes, type parameters and
  the print, which gives `Kind(0x0005)` as Julia does.
- **What a program sees is the type of Julia.** The field has a name with blanks, so no text can name it, and `fieldnames`, `fieldcount`, `getfield` and `hasfield` find no field. There is no default constructor and no `new`. `isstructtype` is
  `false`. For a type that only the run knows, the description of the type has a kind of its own, `VALUE_PRIMITIVE`.
- **`reinterpret` is the only way in and out,** as in Julia. It takes and gives numbers and primitive types of one size.
- **Rejected: a plain type such as `UInt16`.** The compiler knows a plain type by a fixed number, and the type of a program has none.
- **Left out: other sizes than 8, 16, 32 and 64 bits.** The language has no number with them, so no program could make a value.
- **Shown by:** [PrimitiveTypeTest.gl](../../test/PrimitiveTypeTest.gl), which stock Julia runs too.

## 358. The low bits of a number, the members of a union, and `map` with names that only the run knows

**Built** on 2026-12-31 for the conversion of ProjecturEd and of the package JuliaSyntax ([Checker.gl](../../compiler/Checker.gl), [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [TypeQuestion.gl](../../compiler/TypeQuestion.gl),
[TypeQuestion.h](../../runtime/TypeQuestion.h), [OpenOperation.h](../../runtime/OpenOperation.h)). The user gave the conversion the first place on 2026-12-31. The points below are proposals of the assistant.

- **`x % T` is an operation of the compiler,** with the type `T` for its value. It cuts or widens the bits of the number, so it needs one instruction. A character gives the bits of its code point, and a character without one throws an `InvalidCharError`.
- **An own method counts first.** For two values of open types, the run asks the methods of the program, such as `Base.rem(number::Int, level::Level)`, before it takes the bits. An own method for `Type{Level}` is still refused, as for each
  function of the language.
- **`uniontypes(T)` is a question about a type,** beside `subtypes`. The members of a union are in its description, so the run process makes the list, and the code of the program names no type.
- **The order of the members is the one of Julia,** which sorts them when it makes the union: the types with one value, those whose values are only bits, the other ones, and last the types with a type parameter. In each group, the name of the
  module decides and then the name of the type, so `Missing` of `Base` stands before `Nothing` of `Core`, and the types of a program stand last. A type of the library, such as `Dict`, stands there too, and in Julia it is one of `Base`.
  The description keeps its own order, so the text of a union can still have another order than in Julia.
- **`map(f, options)` with `options::NamedTuple`** is a method of the language with a text of its own. It calls the function for each value and makes the tuple from the names of the old one.
- **The other functions stand in the library:** `issingletontype`, `nonnothingtype`, `category_code`, `is_id_start_char`, `is_id_char` and `unsafe_wrap` of a text. A program writes them without `Base`, as each name of the library.
- **`unsafe_wrap(Vector{UInt8}, text)` is a copy.** The array of Julia has the memory of the text. Nobody can write into it there, so a right program sees no difference. **Rejected:** an array over the memory of a text. The search for free memory would then need
  an array whose elements belong to another value.
- **Rejected: `x & 255` in the converter** in place of `x % UInt8`. It needs the type of `x` and another text for each type, and the program would lose the form that a reader of Julia knows.
- **Shown by:** [LowBitsTest.jl](../../test/LowBitsTest.jl), [UnionMemberTest.jl](../../test/UnionMemberTest.jl), [CharacterCategoryTest.jl](../../test/CharacterCategoryTest.jl) and [NamedTupleMapTest.jl](../../test/NamedTupleMapTest.jl), each one beside stock Julia.

## 359. `===`, `!==`, `isa` and `<:` are values, and take no method of a program

**Built** in [Reader.gl](../../compiler/Reader.gl), [SelectionCode.gl](../../compiler/SelectionCode.gl) and [LanguageMethod.gl](../../compiler/LanguageMethod.gl) by the plan
[a-closure-takes-any-number-of-values.md](../../plan/pending/a-closure-takes-any-number-of-values.md). The points are choices of the assistant, and they follow Julia.

```julia
run(func, args, kwargs) = func(args...; kwargs...)
run(===, (1, 1), ())       # true
run(isa, (1, Int), ())     # true
```

- **Why:** the library `Test` of Julia gives the operator of `@test a === b` to a function, which calls it with a list. The other operators could stand there already.
- **Each of the four is a function with one method,** which only the language has. A definition such as `Base.:(===)(first::Card, second::Card)` stays an error, as in Julia. So the compiler knows the code of each call, and no edit of a program changes it.
- **`isa` and `<:` as values take a type that only the run knows.** Another value in its place throws the `TypeError` of Julia.
- **The call of such a value has two values.** Another count or a keyword is an error of the edit when the compiler knows the operator. Else the run ends: Julia throws an `ArgumentError` there, which no program needs.
- **`&&`, `||` and `::` stay out,** because they are no functions in Julia.
- **Rejected: the reader changes `===` as a value to a closure `(a, b) -> a === b`.** The print, the type and `===` of the value would then differ from Julia.
- **Shown by:** [OperatorValueTest.jl](../../test/OperatorValueTest.jl), whose calls have the results and the exceptions of stock Julia.

## 361. A question about the methods of a function takes each function that is a value

**Built** on the branch `questions-about-methods`. The plan is
[the-library-gets-the-functions-that-it-lacks.md](../../plan/pending/the-library-gets-the-functions-that-it-lacks.md). The form and the way to the answer are **a proposal** of the assistant.

A program such as an editor asks whether a function in a variable takes a value, before it calls the function: `applicable(action, document)`. [Decision 111](#111-hasmethod-asks-the-selection-of-the-compiler-or-the-run-process-with-the-block-has-ft)
answers only a `hasmethod` with the name of a function in the text.

- **The forms are those of Julia:** `applicable(f, values...)`, `hasmethod(f, Tuple{T...})`, `hasmethod(f, Tuple{T...}, names)` and `which(f, Tuple{T...}).sig`.
- **Each function has one block of its own,** `asks typeof(f)`, with an entry for each count of values that a method takes. An entry names the slot `has f(Any)`, which decision 111 has already. So a call, a `hasmethod` and an `applicable` have
  one rule and one table for the winner.
- **A program without such a question pays nothing.** The blocks of all functions come in only with the slot `calls of questions`, which the code of a question about an unknown function names.
- **`which` gives a `Method` with one field, `sig`.** The type of a signature is a tuple type. `Tuple{typeof(make),Type{Label}}` is a new kind of type, which stands only as a value.
- **Rejected: the run process answers from the selection of a call.** The block of a call compiles the code of each method, and a question calls none of them.
- **Rejected: `false` where the language does not know the answer,** as for `applicable(sqrt, "a")`. A wrong answer in silence is worse than a run that ends with a message.
- **Rejected: a `Method` with the fields `name`, `file`, `line` and `module` now.** No program that Giulia converts reads them from a `which`. They can come later and change no text.
- **Cost:** `which` is a name of the language, so a program can add methods to it only as `Base.which`. `which(name)` for the path of a program is a method of this function.
- **Shown by:** [MethodQuestionTest.jl](../../test/MethodQuestionTest.jl): each question beside stock Julia, an edit of the methods in a server, and an executable. [RandomMethodTest.jl](../../test/RandomMethodTest.jl): random methods.

## 365. A closure can stand before the first value of its variable

**Built** in [Reader.gl](../../compiler/Reader.gl), [Closure.gl](../../compiler/Closure.gl), [Checker.gl](../../compiler/Checker.gl) and [LlvmText.gl](../../compiler/LlvmText.gl) by the plan
[the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md), for the conversion of ProjecturEd, where 45 functions have this form. The points below are proposals of the assistant.

```julia
read = () -> count + 1         # `count` has no value yet
count = 4
read()                         # 5
```

- **Only the reader knows whether a variable has a value at a place,** because it follows the paths of the text. So it marks each read of a closure that can come too early, and the other parts of the compiler use this mark. A read behind the first value has
  no mark and no test.
- **The variable is there from the start of its scope,** as if `local count` stood there. The function makes its box at this place already, so the check only adds the variable earlier. The first pass of the check finds the closures, and the
  next one has the variable.
- **The box says whether the variable has a value.** No value of a number is free for this, and one rule for all types is simpler than an empty address for some of them. A box that no closure reads too early keeps one field, so other programs pay nothing.
- **A read without a value throws an `UndefRefError`.** Julia throws an `UndefVarError`. This exception needs a number of its own in the compiler and in the machine, and so a new seed. **Open for the next seed.**
- **A `local` behind the closure stays refused,** because the check finds the variables of a `local` at its place in the text.
- **Rejected: `count = nothing` before the closure,** which the converter wrote. The variable then has the type `Union{Nothing,Int}`, and each use of it needs a test.
- **Shown by:** [LateVariableTest.gl](../../test/LateVariableTest.gl), which stock Julia runs too, and by random closures in the comparison `library` (`make_late_body` of [CollectionComparison.jl](../../test/CollectionComparison.jl)).

## 366. A function that takes no own method is a value, such as `string`

**Built** in [Reader.gl](../../compiler/Reader.gl) (`is_fixed_function`), [ClosureCheck.gl](../../compiler/ClosureCheck.gl), [SelectionCode.gl](../../compiler/SelectionCode.gl) and [ListCall.gl](../../compiler/ListCall.gl) by the plan
[the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md), for the conversion of ProjecturEd, where 18 places have this form. The points below are proposals of the assistant.

```julia
map(string, items)
sort!(items; by = string)
Feed(; now = time) = Feed(now)
string(parts...)               # the count of `parts` is known only in the run
```

- **The rule of [decision 359](#359---isa-and--are-values-and-take-no-method-of-a-program) holds for these functions too.** Each of them is a function whose methods only the language has: one for each count of values, with the call by the name as its body. So the
  print, the type and `===` of the value are those of Julia, and no edit of a program changes a call.
- **When the compiler knows the function, the call is the call by the name.** So `map(string, items)` with a `Vector{Int}` needs no selection in the run. `repr` and `println` are the exception: the check changes the values of their call by the name, so the code calls the method
  of the language for values of the type `Any`.
- **`string`, `print`, `println` and `error` take a list whose count only the run knows.** The code of such a list writes one value after the other. The entry of these functions for each count of values uses this code, so `f(a, b, c)` with `f = string` needs no entry of its own.
- **`print` as a value has only this entry,** because `print(io, value)` and `print(value, other)` have the same count.
- **A function that needs a value of an exact type stays out,** such as `wait` and `parse`: its call by the name with a value of the type `Any` is refused, so its method would have no body. **Open.**
- **Rejected: the reader changes `string` as a value to a closure `value -> string(value)`.** Decision 359 has the reasons.
- **Shown by:** [FunctionValueTest.gl](../../test/FunctionValueTest.gl), which stock Julia runs too, and by random calls in the comparison `library` (`make_function_body` of [CollectionComparison.jl](../../test/CollectionComparison.jl)).

## 367. `Vector{T}(items)` selects a method of the library, and `Vector{T}(undef, count)` stays a form of the language

**Built** in [Reader.gl](../../compiler/Reader.gl) (`check_value_call!`, `makes_undefined_array`), [ClosureCheck.gl](../../compiler/ClosureCheck.gl) and [TypeCall.gl](../../compiler/TypeCall.gl) on the branch `late-first-values`, step 4, part 4.6. **The owner** said on 2026-12-31 that
Giulia learns the small forms of Julia, so that a converted text keeps its form. The rest is a proposal of the assistant.

```julia
values = Vector{Any}(items)
rows = Vector{Vector{Int}}()
marks = Vector{Union{Int,Nothing}}(nothing, 3)
lists = map(Vector{Any}, rows)
```

- **The calls are methods of the library,** as `Matrix{T}(items)` of [decision 327](#327-arraytn-is-a-struct-that-the-compiler-defines-and-all-its-functions-are-in-the-library): `Base.Vector{T}(items::A) where {T, A<:AbstractVector}`, `Base.Vector{T}()` and `Base.Vector(items)` in
  [array.gl](../../library/library/array.gl). A program can write a method for its own type.
- **`Base.Vector{T}` and `Base.Array{T,1}` are one name,** and the program shows the first one, as it shows `Base.Matrix{T}` for `Base.Array{T,2}`.
- **`Vector{T}(undef, count)` stays a form of the language,** because the compiler counts its bytes and the library needs it for its own arrays. The reader knows it by the name `undef` and two values. Each other call has a tree of its own: the call of the type as a value.
- **One block for the calls of all array types.** The description of a type names the block with its constructors, so that `kind(items)` finds them. An array type is in nearly each description. With a block for each type, the server compiled a code for each pair of an
  array type and a list, and it went over its limit of memory. The shared block gives the type to the selection, as the block for the types that only the run makes.
- **An error in such a method blocks each test that has an array in the place of an open type,** because a call of a type that only the run knows can reach it.
- **Open: the call of an array type that only the run makes,** as `Vector{typeof(value)}(items)`. It ends the run with the reason that Giulia has no such call yet.
- **Rejected: `Vector{T}(items)` as a form of the language, as `T[items...]`.** A program could then write no method for its own type, and Julia lets it do so.
- **Shown by:** [ArrayMethodTest.gl](../../test/ArrayMethodTest.gl), which stock Julia runs too, `test_checker_checks_a_call_of_an_array_type` of [CheckerTest.gl](../../test/CheckerTest.gl), and random calls in the comparison `library` (`make_vector_body` of
  [CollectionComparison.jl](../../test/CollectionComparison.jl)).

## 370. A `declares` holds a list of facts, and a `!` says that something can not happen

**Built** on the branch `facts-with-not`. The plan is [a-declares-holds-a-list-of-facts.md](../../plan/done/a-declares-holds-a-list-of-facts.md). **The form: the owner, 2026-12-31.**
**More than one line in a method, the word with its `!`, and the form of a field: a proposal.**

```julia
function find(items::Vector{Item}, count::Int)::Item
    declares(!outside_effect, throws(NotFound), ends(measure = count))   # three facts
    keeps(Query, !writes)                                                # a set and a word
```

- **A `!` means "can not happen".** The words `!outside_effect`, `!writes`, `!throws` and `!makes` are the yes of a fact, and the words without the `!` are its no. So a reader who knows one of the four pairs knows
  each of them. Before, the yes had the words `no_outside_effect`, `reads_only`, `throws_nothing` and `makes_nothing`, which are no words of the language any more.
- **A `!` before a word that promises something is an error of the reader,** as `!ends` and `!same_result`. Such a text would say "this method can run without an end", which helps no caller.
- **A comma means "and", and there is no "or".** A caller can rely on each fact alone. Two facts with an "or" give it neither of them.
- **The values of a fact stand in its parentheses:** `writes(counter, Shape.size)`, `throws(NotFound, DivideError)`, `makes(bytes = 48)`, `ends(measure = count)`, `ends(depth = 50)`. **Rejected: one list for the fact and
  its values,** as `declares(throws, NotFound)`. A second fact in the line then has no place.
- **`keeps` and `restrictions` have the same words,** and a named set stays a name, as in `keeps(Query, ends)`.
- **The lines stay as the author wrote them.** A method can have more than one `declares`, each with its comment. The store keeps the lines as one part, and a merge compares this part as a whole. **Rejected: one
  line for each method.** A comment about one fact then loses its place.
- **The same fact two times is an error,** in one line and in two lines, and so is `writes(counter)` beside `!writes`.
- **In the tree, the word has its `!`.** A `NODE_DECLARES` has a `NODE_FACT` for each fact, with the name `!writes`. So a rule compares one word. **Rejected: a call of `!` in the tree.** Each reader of a fact then has two forms for a yes.
- **The meaning does not change:** the same summary, the same machine code and the same check at the safety level 2. A report of a broken declaration shows the fact alone, as `!writes` or `ends(measure = count)`, because the
  line can have others that hold.
- **The text is a correct expression of Julia,** so a program with facts [runs in plain Julia with a few definitions](../package/compiler/language.md#a-program-with-facts-in-plain-julia). One form does not run there: a field, as in
  `writes(Shape.size)`. **Rejected: the pair `writes(Shape => :size)`,** which runs there. The name of the field is then a symbol and no use of the field, so a rename does not find it.
- **Cost:** a saved file with an old word is refused, because no version has backward compatibility yet.
- **Shown by:** [ReaderTest.gl](../../test/ReaderTest.gl), [PrinterTest.gl](../../test/PrinterTest.gl) and [CheckerTest.gl](../../test/CheckerTest.gl) for the form and its errors, and the programs of
  [LanguageComparison.jl](../../comparison/LanguageComparison.jl), of which one is the program of `language.md` in plain Julia. [ConditionComparison.jl](../../test/ConditionComparison.jl): random facts in one line and in more
  lines, beside the checks of `ConditionChecks.jl`.

## 372. A program writes its own executable with `build_program`

**Built** on the branch `build-from-inside` ([ProgramBuild.gl](../../parser/ProgramBuild.gl), [program-build.md](../package/parser/program-build.md)). **The user** decided on 2026-12-31 that the function exists: "first, add the
build_program function". The use is a program that edits itself, writes its new version into its own file, and is another program at its next start. The points below are **proposals** of the assistant.

```julia
edit = edit_program("function get_number()\n    return 1\nend")
build_program(edit.branch, "main()", "/home/me/counter")
```

- **The function does the work of `giulia build`** and gives the same bytes. It takes a branch, so a program can build only what a person can build too.
- **A build that fails throws a `BuildException`** with the answer of `giulia build` as its message, as an `EditException` has the one of `giulia set`. The old file stays as it was.
- **The new file takes the part of `giulia` from the file that runs.** This part stands before the program in the file. **Rejected:** the program `giulia` of the store. It can have another version than the compiler of the program.
- **The new file names the store of the old one.** So the next version can edit itself too, and the working folder of the process does not count.
- **One build at a time writes an unfinished file,** also in `giulia build`, because it takes a lock of `<path>.new`. Two processes of one program can write the same path at the same time, and without the lock, a start could find a file with
  the bytes of both. A build makes this file itself, or takes the one that a killed build of the same user left. **Rejected:** the number of the process in the name of this file. A process that signal 9 ends would leave a file that no later build uses.
- **Rejected: the options of `giulia build`** for the size, the safety level and the processor. No program needs them now, and they can come later as keywords.
- **Rejected: the number of a version in place of the branch.** `giulia build` takes a branch, and one form for both is enough.
- **Cost:** a build from inside does not use the parts that the last build of a server kept, so it looks at each function of the program again.
- **Shown by:** [ProgramBuildTest.jl](../../test/ProgramBuildTest.jl).

## 373. Without a name, an edit goes on in the branch that the file came from

**Built** on the branch `build-from-inside` ([ProgramEdit.gl](../../parser/ProgramEdit.gl), [program-edit.md](../package/parser/program-edit.md#the-branch)). **The user** decided on 2026-12-31: "go on in the branch that the file came
from by default". The question was where a program that wrote its own executable puts the edit of its next run. Before, each process made a new branch, so ten runs left ten branches.

- **The file says its branch.** An executable has the name of its branch and the number of its program already, so nothing new is in the file or in the store.
- **The edit goes there only when the branch still has the program of the file** (a proposal of the assistant). When a person or another process edited the branch meanwhile, the edit makes a new branch from the program of the file, and the
  edits of the others stay as they are. **Rejected:** a merge in silence. The process would not know the edits of the others, and its next executable would have them.
- **A file from `main` gets a branch of its own** (a proposal of the assistant, and not a word of the user), because other branches start from `main`. The same holds for a branch with the setting `tests` or `git`, whose work a program can not do.
- **The name of the branch of the file is allowed as `branch`** (a proposal of the assistant), also `main`. The name of each other branch that is there is refused, as in decision 349.
- **A stopped edit gives the branch its program from before.** Only a branch that the edit made goes away.
- **It counts for each branch,** also for one that a person made and built with `giulia build`. The words of the user name no exception.
- **Shown by:** "the branch of a program" in [ProgramEditTest.jl](../../test/ProgramEditTest.jl), `check_branch_of_file` in [ChangeChecks.gl](../../test/ChangeChecks.gl), and the branches of the four runs, of an edit of a person and of a file
  from `main` in [ProgramBuildTest.jl](../../test/ProgramBuildTest.jl).
