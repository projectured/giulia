# The compiler

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [concepts.md](../../design/concepts.md)

The folder [compiler/](../../../compiler/) holds the compiler. The compiler is a program in its own language, so its files end in `.gl`.
It compiles itself. This document says what the compiler takes, what it gives, and which file does which part of the work.

## What the compiler takes and what it gives

The compiler is a set of functions. It opens no file, no socket and no database, and it calls neither LLVM nor git. A server calls its functions
and does the work with the outer world.

| The compiler takes | The compiler gives |
| --- | --- |
| the text of one or more definitions, and the group that gets them | an edit of the program: new things, new versions of parts, or a list of errors |
| a thing and a command, such as `rename` or `move` | an edit of the program |
| a question about the program | the answer: an error, a layout, a result type, the text of a function for LLVM, the key of its machine code |
| a program | its text: of one thing, of one group, or of the whole program |
| two programs and the program that both come from | the merged program, or the conflicts |

So each server gives the compiler the same input, and each server gets the same result. This rule lets the project run two servers
on one compiler ([server.md](../server/server.md), [julia-package.md](../julia/julia-package.md)).

## The conditions in its source

Some methods of the compiler say what they require from their caller and what they provide, as each program of the language can
([decision 116](../../design/architecture-decisions.md#116-the-compiler-checks-the-conditions-of-its-own-source)). The checks run at level 2
in each place where the compiler runs: in its machine code, in the compiler in Julia, and in the server in the language, which compiles the files
of `compiler/` too. A file of `compiler/` belongs to the compiler program and to the server program, so a condition there must only read in both.

## From a text to machine code

```
 the text of a definition
        │  Token.gl        the tokens
        │  Parser.gl       a tree for each definition; a construct outside the language becomes a node with a message
        │  Reader.gl       the rules that one definition can break alone
        ▼
 a tree and its notes ───── Printer.gl ────> the text again, with each space and each line end from the printer
        │  Binder.gl       each name becomes the number of a thing, or an open name
        ▼
 the things of the program ── Thing.gl, Use.gl, Place.gl
        │  Question.gl     which questions the edit reaches
        │  Layout.gl       the answers about structs
        │  Checker.gl      the answers about types, methods and errors
        │  LlvmText.gl, LlvmOperation.gl, OpenOperation.gl, LlvmTuple.gl, CFunction.gl, CMemory.gl, Description.gl
        │  CodeText.gl     the whole text of a function for LLVM, with its copies
        ▼
 the text for LLVM, and its hash, which is the key of the machine code
        │  the server      LLVM, and the block in the code file
        ▼
 a block of machine code
```

Three documents describe the steps:

- [language.md](language.md) says which texts the compiler accepts.
- [program.md](program.md) says what the things are, how a name finds its thing, and how two programs merge.
- [questions.md](questions.md) says how the compiler keeps an answer and when it computes an answer again.
- [machine-code.md](machine-code.md) says what the code of a function looks like and what the run process must give it.

## The files

The table follows the order of [server/groups](../../../server/groups). The last row has the two files that are not in that list. The list `FILES` of
[CompilerInJulia.jl](../../../src/CompilerInJulia.jl) has them: `EmptyStore.gl` before `Question.gl`, and `NoStore.gl` after `Thing.gl`.

| File | What it does |
| --- | --- |
| [Text.gl](../../../compiler/Text.gl), [TextTable.gl](../../../compiler/TextTable.gl), [NumberMap.gl](../../../compiler/NumberMap.gl) | texts as bytes; a table that gives each text a number; a table from a number to a number, the slots that each answer names, and the slots that a program needs now |
| [FixedNames.gl](../../../compiler/FixedNames.gl) | the names that the compiler knows |
| [Token.gl](../../../compiler/Token.gl), [Node.gl](../../../compiler/Node.gl), [FloatBits.gl](../../../compiler/FloatBits.gl), [Type.gl](../../../compiler/Type.gl), [Note.gl](../../../compiler/Note.gl), [Parser.gl](../../../compiler/Parser.gl) | a text to tokens; a tree and its text; the bits of a written float, exactly rounded, which the compiler computes with whole numbers; a type as a name, with the arrays and the unions; the comments and the spelling of the numbers, which stand beside the tree; tokens to trees |
| [JuliaNames.gl](../../../compiler/JuliaNames.gl) | the names of functions, types and macros that Julia has already |
| [Reader.gl](../../../compiler/Reader.gl) | the rules of one definition alone; a definition of each method inside a struct, and the text of each definition |
| [BracesType.gl](../../../compiler/BracesType.gl) | the types with type parameters, such as `Box{Int}`, `Box` and `Box{<:Item}`: their trees, what they share, and the names for a type |
| [TypeMatch.gl](../../../compiler/TypeMatch.gl) | the methods with type parameters: the slots of an exact code and of a general code, the types that a call finds for the type parameters, and which of two methods accepts fewer types |
| [GeneralCheck.gl](../../../compiler/GeneralCheck.gl) | the own check of a method with type parameters: it finds what is wrong for each type, with an unknown type in the place of each type parameter; and the second check of a function with a blocked call, which decides which of its errors stay and which uses of a field get its number |
| [Stop.gl](../../../compiler/Stop.gl) | the places where an exact code stops because of its types, those where a general code stops because it names a type parameter, and the calls that never come back |
| [TypeParameter.gl](../../../compiler/TypeParameter.gl) | the type parameters of a definition, the types in braces, and the slot of a method with type parameters |
| [Val.gl](../../../compiler/Val.gl) | `Val(x)` and `Val{K}`: the type of such a call, the value that a type parameter stands for, and the 8 bytes of a `Val` |
| [Printer.gl](../../../compiler/Printer.gl) | a tree and its notes to a text. It decides each line end and each space of a content. |
| [Macro.gl](../../../compiler/Macro.gl) | the forms of [a macro](language.md#macros), from the tokens to the text: its definition, its call, and a `quote` with a name for the value of each `$` |
| [Field.gl](../../../compiler/Field.gl), [Question.gl](../../../compiler/Question.gl) | the parts of an answer; the questions, the records, and the way of an edit |
| [Layout.gl](../../../compiler/Layout.gl) | the answers about structs and abstract types |
| [Subtype.gl](../../../compiler/Subtype.gl), [Selection.gl](../../../compiler/Selection.gl) | the open types, the boxes and the rule of the subtypes; the method that a call with exact types calls; the methods of a name with the default constructor of a struct; the methods that can fit a call with values of open types, and the names of the record of a test |
| [OpenField.gl](../../../compiler/OpenField.gl) | the use of a field when the compiler does not know the struct of the object: the struct that a use means, the type of the result, and the names of the fields for a run process |
| [OwnProperty.gl](../../../compiler/OwnProperty.gl) | the own methods of `getproperty` and `setproperty!`: what `x.name` means for a struct that has one, the check of such a use and its code |
| [OpenProperty.gl](../../../compiler/OpenProperty.gl) | the use of a property whose own method only the run knows: the call that such a use is, its check, its code, and the block `properties` with the codes that it can run |
| [Keyword.gl](../../../compiler/Keyword.gl) | the keywords of a call and of a method: the slots with keywords, their result types and their selection, the trees of the body and of the small codes, the answer about the definition, and the definition behind each of these slots |
| [LanguageText.gl](../../../compiler/LanguageText.gl) | the methods of the language that are ordinary code of the language, as text: those of `write` and of `Base.take!`; how a call finds one of them |
| [LanguagePrint.gl](../../../compiler/LanguagePrint.gl), [CharacterClass.gl](../../../compiler/CharacterClass.gl) | the print of each value in the language: the functions as text, the method that a call of `show` or `print` selects, and the tree of the print of an exact type; the characters and the operators for the print of a symbol |
| [LanguageMethod.gl](../../../compiler/LanguageMethod.gl) | the methods of the functions of the language: which calls are instructions, and the trees of the fallbacks, such as `a != b`, `a < b` of two structs, `==` of two arrays and `iterate` of an array |
| [SelectionCode.gl](../../../compiler/SelectionCode.gl) | the code of the slots behind a call with values of open types: `select`, the block `methods`, and the entries `open`, `boxed` and `called`; the block `has` of a `hasmethod` that the run process answers |
| [TypeCall.gl](../../../compiler/TypeCall.gl) | the call of a type that only the run knows, such as `type(value)`: the block with the constructors of a type, their entries, the marks that bring such a block into a program, and the type `kind{V}` |
| [MethodQuestion.gl](../../../compiler/MethodQuestion.gl) | the questions about the methods of a function value: `applicable` and a `hasmethod` that the run process answers, from the reader to the block `asks typeof(f)` |
| [Signature.gl](../../../compiler/Signature.gl) | `which(f, Tuple{T...})`: the type of the signature of a method, such as `Tuple{typeof(make),Type{Label}}`, and the block `signature f(Any)` |
| [MadeType.gl](../../../compiler/MadeType.gl) | the types that only the run makes: the open type that the checker gives such a value, the block `forms Box`, and the code of the values of these types in the general code of a method |
| [ArrayType.gl](../../../compiler/ArrayType.gl) | the type of the elements of an array without a written type, as `promote_type` and `typejoin` of Julia find it, and the type above it when only the run knows the types of the values |
| [Closure.gl](../../../compiler/Closure.gl) | the closures in the text of a method: the variables that each one uses, its slot, the tree of its code, and the answer about it |
| [Tuple.gl](../../../compiler/Tuple.gl) | the rules of a tuple type: its parts, its layout, the subtype, the type that two tuple types join to, and its name |
| [NamedTuple.gl](../../../compiler/NamedTuple.gl) | the type of a tuple whose parts have names, how the reader reads it, and how the printer prints it and its values |
| [Checker.gl](../../../compiler/Checker.gl), [ClosureCheck.gl](../../../compiler/ClosureCheck.gl), [TupleCheck.gl](../../../compiler/TupleCheck.gl), [ListCall.gl](../../../compiler/ListCall.gl) | the answer about the types of a function; the check of a closure at its place, of the call of a value, and of `value::Type`; the check of a tuple, of its parts, and of a value that is taken apart; the check of a call with the elements of a list |
| [LanguageError.gl](../../../compiler/LanguageError.gl) | the errors in the methods of the language, such as a print that reaches a call which the run can not select: the walk from a call to these errors, and the message at the call |
| [Condition.gl](../../../compiler/Condition.gl), [Summary.gl](../../../compiler/Summary.gl), [Cycle.gl](../../../compiler/Cycle.gl), [Bound.gl](../../../compiler/Bound.gl) | the side parts of a method, such as its `requires`; the facts of a method, and the rule of each `declares`; the cycles of calls, whose methods are solved together; the depth of the calls and the bytes that a call makes |
| [Iteration.gl](../../../compiler/Iteration.gl) | the loop over a value of the program: the parts of its text with the calls of `iterate`, their check, their facts and their code |
| [JoinedLoop.gl](../../../compiler/JoinedLoop.gl) | the loop over `enumerate(items)` and over `zip(items, others)`: the hidden variables with the count and the elements, the walk through a later list of an open type, the tuple of each pass, their check, their facts and their code |
| [StructCondition.gl](../../../compiler/StructCondition.gl), [StructStep.gl](../../../compiler/StructStep.gl), [StructCheck.gl](../../../compiler/StructCheck.gl) | the condition of a struct: the rule of a `maintains`, the steps of a method that can break it, and the code that checks it |
| [PrecompileLine.gl](../../../compiler/PrecompileLine.gl) | the rule of a line `precompile`, which names the types for which a method has a code of its own, and the codes that the lines give to a call |
| [Restriction.gl](../../../compiler/Restriction.gl) | the restrictions that a method keeps: the words, the sets, the line of a function with its set, and the one rule that a method, a condition and a measure follow |
| [Cause.gl](../../../compiler/Cause.gl) | why a fact of a method has its value: the way to the step that is the cause, and the text of each step for a person |
| [LlvmHelper.gl](../../../compiler/LlvmHelper.gl), [LlvmText.gl](../../../compiler/LlvmText.gl), [LlvmOperation.gl](../../../compiler/LlvmOperation.gl), [OpenOperation.gl](../../../compiler/OpenOperation.gl), [LlvmTuple.gl](../../../compiler/LlvmTuple.gl), [CFunction.gl](../../../compiler/CFunction.gl), [CMemory.gl](../../../compiler/CMemory.gl) | the code that each function can use, such as the check of an index; the code of statements and calls; of operators and functions of the language, and of them with open types; of tuples; of C functions; of the reads and the writes of the memory of C, with their check |
| [FieldName.gl](../../../compiler/FieldName.gl) | the functions that find a field by its name, such as `getfield`, `hasfield` and `fieldnames`, or a property, such as `getproperty`: their check and their code |
| [FieldNumber.gl](../../../compiler/FieldNumber.gl) | the field with a number, as in `getfield(label, 1)`: its check and its code |
| [TypeQuestion.gl](../../../compiler/TypeQuestion.gl) | the questions about a type, such as `nameof`, `supertype`, `<:` and `subtypes`: their check, the answers of the compiler, their code, and the lists of types that only the run process reads |
| [ScopedValue.gl](../../../compiler/ScopedValue.gl) | the scoped values: the errors of a definition, the method that gives the first value, and the check and the code of a read and of a `with` |
| [Arena.gl](../../../compiler/Arena.gl) | the open arenas: the forms of `run_in_arena`, `make_beside`, `place_beside`, `search_arena` and `set_search_limit!`, the check, the facts and the code of each one, and the check of a write of a reference |
| [PlacedValue.gl](../../../compiler/PlacedValue.gl) | the value of a place that a method of `convert` changes: the call that the check puts around the value, and the code of this call at the place |
| [ComputedConstant.gl](../../../compiler/ComputedConstant.gl) | the computed constants: the method that gives the value, the errors of a definition and of a write, and the facts and the code of a read |
| [DottedCall.gl](../../../compiler/DottedCall.gl) | the meaning of a call with a dot, such as `f.(items)`, `a .+ b` and `items .= f.(values)`: one list from a rule or one loop with writes over the places of its values, and the calls of the library around it |
| [BlockValue.gl](../../../compiler/BlockValue.gl) | the value of a block, of an `if`, of a `?`, of a `try` and of an assignment: the steps that the check puts in its place; the blocks for a `let` and a `local` |
| [Jump.gl](../../../compiler/Jump.gl) | the labels and the jumps of a function: the rules of the reader for their places and for the values of the variables, the types at a label, and the way of a run to a label |
| [Command.gl](../../../compiler/Command.gl) | the literal of a command: its words, the call of `cmd_gen` that the checker puts in its place, and its print |
| [PatternLiteral.gl](../../../compiler/PatternLiteral.gl) | the literals of a pattern and of the text of a change: their text and flags, the constant of each one, and the call of `r_str` or `s_str` that computes it |
| [Task.gl](../../../compiler/Task.gl) | the tasks: the forms of `Task`, `schedule`, `wait`, `fetch` and `notify`, and the check, the facts and the code of each one |
| [Random.gl](../../../compiler/Random.gl) | the random numbers: the forms of `rand` and `Random.seed!`, and the check, the facts and the code of each one |
| [File.gl](../../../compiler/File.gl) | `call_system`: the names of its functions with the types of their values, and the check, the facts and the code of a call |
| [Description.gl](../../../compiler/Description.gl) | the description of a type: its kind, its size, the place of each pointer in it, the abstract types above it, the types in its braces, how `===` compares two of its values, and the kind, the name and the fields that the print and `objectid` read |
| [CodeText.gl](../../../compiler/CodeText.gl) | the whole text of a function, with its copies |
| [Request.gl](../../../compiler/Request.gl) | a request of an instance as a function: its reader, its check, its blocks in memory, and the slot of the type of its value |
| [Place.gl](../../../compiler/Place.gl), [Use.gl](../../../compiler/Use.gl), [Thing.gl](../../../compiler/Thing.gl) | the keys of the places; the uses in a tree; the things of a program with their parts, and which thing uses which other one |
| [Binder.gl](../../../compiler/Binder.gl), [Edit.gl](../../../compiler/Edit.gl) | puts a text into a program; the edits without a text, such as another name |
| [ShownText.gl](../../../compiler/ShownText.gl) | the names that an agent sees, and the inner methods in the text of a struct |
| [SavedText.gl](../../../compiler/SavedText.gl) | the text of each thing and of each group, for an agent and for git, which is made again only when a part of it changed |
| [Query.gl](../../../compiler/Query.gl) | where a thing is used, what the groups hold, where a text stands, and which lines of a text are new |
| [NeededSlots.gl](../../../compiler/NeededSlots.gl) | which codes that the compiler makes itself the definitions of a program need now, such as the general code of a function that a call reaches only as a value |
| [ExactMessage.gl](../../../compiler/ExactMessage.gl) | what a server says about the exact codes of the methods with type parameters: a warning at the call that leads to a stop, and an error in the method |
| [Load.gl](../../../compiler/Load.gl) | the way back from the files to the things |
| [WholeText.gl](../../../compiler/WholeText.gl) | the text of a whole program with a line for each group, and the edit that makes the program equal to such a text |
| [Merge.gl](../../../compiler/Merge.gl) | brings the edits of one program into another one: of a branch, or of a request that names an older program |
| [EmptyStore.gl](../../../compiler/EmptyStore.gl), [NoStore.gl](../../../compiler/NoStore.gl) | the functions of a store for a program that has none ([questions.md](questions.md#a-program-with-a-store-and-without-one)) |

## The rules of the folder

- The compiler uses only its own language. Each construct that it uses is in the table of [language.md](language.md).
- The compiler keeps no state outside its arguments. The program, the questions and the settings are values that the caller gives.
- A file of the compiler holds no address and no number of a process. So the same machine code of the compiler runs in each process and
  in each server.

[architecture-invariants.md](../../rule/architecture-invariants.md) states these rules with the tests that keep them.

## Limits of today

- A text that names no group goes into the group `main.gl`. The compiler has no other rule for the group of a new thing.
- The compiler uses no macros, because no macro runs yet ([language.md](language.md#macros)), and no type parameters. So its files repeat some code for each type of
  element.
- The limits of the language, of the merge and of the questions stand in the documents of these parts.
