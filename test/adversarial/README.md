# The faults that the adversarial search found

This folder has 140 test files. Most files show one fault of Giulia, or some faults with one cause. The first comment of a file has the smallest example and the command that runs the test. A test compares Giulia with stock Julia, or
with a rule of the documentation. It fails while its fault is there, and it passes after the repair.

A fault without a number has an empty first column. The state of each file is its result on the commit 40ee4a449 of the branch `choose-by-tuple-parts`, on 2026-12-30.

## The test passes

| Fault | What it shows | Test file |
| --- | --- | --- |
| 53 | A circle with a type parameter and without written result types gives no error. | [CircleWithTypeParameter.jl](CircleWithTypeParameter.jl) |
| 56 | A default value of a wrong type blocks a test, and the edit shows no error. | [WrongDefaultOfKeyword.jl](WrongDefaultOfKeyword.jl) |
| 60 | A closure as a keyword and a default value that the call leaves out give a wrong error. | [KeywordClosureWithDefault.jl](KeywordClosureWithDefault.jl) |
| 61 | An empty `T[]` in general code takes the result from each test of the branch. | [EmptyArrayBesideCondition.jl](EmptyArrayBesideCondition.jl) |
| 63 | After an edit, an old form of a method blocks a test, and the list of errors is empty. | [TypeParameterForDefaultValue.jl](TypeParameterForDefaultValue.jl) |
| 65 | An edit that takes a type parameter away and has an error is lost with "a fault in the server". | [ErrorAfterTypeParameter.jl](ErrorAfterTypeParameter.jl) |
| 67 | A keyword that only another method has blocks a test without a message. | [KeywordOfAnotherMethod.jl](KeywordOfAnotherMethod.jl) |
| 73 | A tuple with names from general code forgets the type of its part, so `===` and `isa` are wrong. | [NamedTupleOfGeneralCode.jl](NamedTupleOfGeneralCode.jl) |
| 76 | A closure in a field of an abstract type with braces refuses the edit with "a fault in the server". | [ClosureInFieldOfAbstractType.jl](ClosureInFieldOfAbstractType.jl) |
| 78 | A place without a value, whose type is a closure, ends the process with signal 11. | [EmptyPlaceOfClosure.jl](EmptyPlaceOfClosure.jl) |
| 83 | A struct cannot go away while a function prints a list of it. | [PrintOfListAfterDelete.jl](PrintOfListAfterDelete.jl) |
| 83 | The same for a list of a union with `Nothing`. The first repair of 83 does not cover this case. The branch `wrong-answers` 8b7953d50 does. | [PrintOfUnionAfterEdit.jl](PrintOfUnionAfterEdit.jl) |
| 84 | An instance keeps a type as a value. After an update, it is not `===` to the new type. | [KeptTypeAfterUpdate.jl](KeptTypeAfterUpdate.jl) |
| 95 | The log of the store grows without a limit while a client sends edits without a pause. | [LogOfBusyStore.jl](LogOfBusyStore.jl) |
| 104 | An instance keeps a type as a value. After a `collect`, it is not `===` to the type of the program. | [TypeInInstanceAfterCollect.jl](TypeInInstanceAfterCollect.jl) |
| 110 | A call that selects in the run and gives `()` hands a wrong value to its caller. | [EmptyTupleOfOpenCall.jl](EmptyTupleOfOpenCall.jl) |
| 111 | An own property that calls itself is refused, although its result type `Any` is written. | [OwnPropertyThatCallsItself.jl](OwnPropertyThatCallsItself.jl) |
| 112 | An own `getproperty` reads the field of the wrong struct when a loop variable has the name of the object. | [OwnPropertyWithOneNameTwice.jl](OwnPropertyWithOneNameTwice.jl) |
| 117 | A request with `count::Int` does not find the variable `count` of the instance. If the program has a constant with this name, the request gives its value without a message. A repair is on the branch `typed-names-in-requests`. | [NameWithTypeInRequest.jl](NameWithTypeInRequest.jl) |
| 120 | A struct that the program prints cannot get a type parameter. | [TypeParameterOfPrintedStruct.jl](TypeParameterOfPrintedStruct.jl) |
| 122 | A test keeps "passed" after a rename of `Pair`, although each new run stops. | [RenameOfPair.jl](RenameOfPair.jl) |
| 128 | `uses` leaves out the uses of a property that a struct hands on, when the method has a type parameter. | [UsesOfHandedName.jl](UsesOfHandedName.jl) |
| 134 | A range as the index of a tuple throws a `MethodError`, and Julia has a result. | [RangeAsOpenIndex.jl](RangeAsOpenIndex.jl) |
| 135 | A program with `f(items...)`, where `f` is an argument, cannot go into a store. | [ListCallOfValue.jl](ListCallOfValue.jl) |
| 136 | An error at a call with `options...` gives "a fault in the server" in place of its message. | [ErrorOfListedKeywords.jl](ErrorOfListedKeywords.jl) |
| 137 | `no_such(items...)` gets no error in the edit. | [ListCallOfMissingFunction.jl](ListCallOfMissingFunction.jl) |
| 138 | `map` of a tuple with names throws a `MethodError` in a server, and an executable ends with the message of a limit. | [MapOfOpenNames.jl](MapOfOpenNames.jl) |
| 139 | A type parameter that stands for `Type` counts as a `DataType`. | [TypeOfTypeParameter.jl](TypeOfTypeParameter.jl) |
| 142, 144 | `hasmethod` with a `Val` in the braces gives a wrong answer or ends the process. | [HasmethodWithVal.jl](HasmethodWithVal.jl) |
| 145, 146 | `invoke` selects by the value and not by the types in the braces. For 145, Giulia now refuses the call with a clear error. | [InvokeSelectsByType.jl](InvokeSelectsByType.jl) |
| 150 | `Crate{String}(items...)` runs the constructor of `Crate{Int}`. | [ListCallOfOtherType.jl](ListCallOfOtherType.jl) |
| 151 | A keyword with the type `T` of a constructor and an open value give "a fault in the server". | [KeywordOfTypeParameter.jl](KeywordOfTypeParameter.jl) |
| 152 | A call with a list and a keyword gives "a fault in the server" when one method has no such keyword. | [ListCallWithKeyword.jl](ListCallWithKeyword.jl) |
| 154 | Random edits: both servers must name the same callers after each edit. | [CallersOfBothServers.jl](CallersOfBothServers.jl) |
| 155 | `explain` ends with "a fault in the server" when a method has an argument without a name, such as `::Int`. | [ExplainUnnamedArgument.jl](ExplainUnnamedArgument.jl) |
| 157 | The print of a union has a random order of its members. A test can pass on one computer and fail on another one. | [OrderOfUnionInText.jl](OrderOfUnionInText.jl) |
| 165 | `explain` shows `Val(:dark)` and `Val(:light)` both as `Val()`. | [ExplainValWithoutValue.jl](ExplainValWithoutValue.jl) |
| 170 | A request of an instance reaches a method with a type parameter and an error. The answer is "a fault in the server" and does not name the error. | [RequestReachesErrorWithTypeParameter.jl](RequestReachesErrorWithTypeParameter.jl) |
| 174 | After an edit, `blocked_count` still counts two functions that call each other and that nothing else calls. The errors and the tests are right. | [CountOfBlockedFunctions.jl](CountOfBlockedFunctions.jl) |
| 177 | A program calls a method with a type parameter only as a value, as in `apply(f, x)`. `set` hides the error of the method, and the test ends with "a fault in the server". Stock Julia runs such a program. | [FunctionValueWithTypeParameter.jl](FunctionValueWithTypeParameter.jl) |
| 189 | An instance with `--no-backup` can crash after a request that reached its time limit inside a search for free memory. All its variables are gone. On `main`, 13 of 14 instances crashed after at most 6 such requests. With a backup, 3 of 3 instances stayed, in a run process with my checks. | [TimeLimitInsideSearch.jl](TimeLimitInsideSearch.jl) |
| 244 | A `convert` with a type parameter stops for one type. A call by name gives a warning and runs as in Julia, but a place that needs it gives an error, and the function can not run. | [PlaceBesideConvertThatStops.jl](PlaceBesideConvertThatStops.jl) |
| 244 | Messages name `%placed(Type{Radius}, Int)`, which no command can show, in place of the `convert`. | [PlaceBesideConvertThatStops.jl](PlaceBesideConvertThatStops.jl) |
| 248 | `bind main @document double` connects the calls of a macro to an ordinary function. `show` then writes `@ouble₅ 1`. `save` writes this text into the files of git, and `load` gives another program. `get_macro_word` in `compiler/Macro.gl` removes the first byte of a name without a check that it is `@`. | [BindOfMacroToFunction.jl](BindOfMacroToFunction.jl) |
| 254 | `showerror` of the `FieldError` of a tuple with names writes `type @NamedTuple`, and Julia writes `type NamedTuple`. | [FieldErrorOfNamedTuple.jl](FieldErrorOfNamedTuple.jl) |
| 255 | `deepcopy((a = 1,))` throws a `MethodError`. The library has a method for `Tuple`, but none for `NamedTuple`. | [DeepcopyOfNamedTuple.jl](DeepcopyOfNamedTuple.jl) |
| 258 | `push!(lists, maybe(1))` with `lists::Vector{Vector{String}}` and a value of the type `Union{Nothing,Vector{String}}`: "there is no method convert(Type{Vector{String}}, Nothing)". The same at a field, an element and a result. | [PlacesWithType.jl](PlacesWithType.jl) |
| 258 | `names[1], paths[1] = "a", hide("b")` with a part of the type `Any` or `Union{Nothing,…}`: "a part of a tuple changes by no method of `convert` yet". | [PlacesWithType.jl](PlacesWithType.jl) |
| 258 | `function get(value)::AbstractVector; return value; end`: "the type AbstractVector as a value is not in the language yet". | [PlacesWithType.jl](PlacesWithType.jl) |
| 316 | `find(hide(1), (a = Dot(1),))` takes the method `find(y::Int, x::@NamedTuple{a::Kind{T}}) where {T}`, and stock Julia throws a `MethodError`. It needs a tuple with names, an abstract type with a type parameter in it, and another argument of an open type. | [OpenCallWithNamedTuple.jl](OpenCallWithNamedTuple.jl) |
| 317 | `f(x::Union{Nothing,Row{T}}, y::S)::Int where {T,S}` for a struct `Row` without type parameters: "a fault in the server: the index 1 is outside, the number of elements is 0". It is the rest of 101. | [UnfitBracesOfMethods.jl](UnfitBracesOfMethods.jl) |
| 342 | A call that fits `Union{Type{<:Shape},Type{Round}}` and `Type{<:Union{Round,String}}` runs the first method with no message. Julia runs the second one, and none of them accepts fewer types. A union of two tuples, one inside the other, has the same fault. | [UnionWithInnerTypePart.jl](UnionWithInnerTypePart.jl) |
| 375 | `invoke` of a method whose tuple type has a `Vararg`, for a tuple literal with a part of an open type, ends the edit with "a fault in the server". | [InvokeWithRestOfTuple.jl](InvokeWithRestOfTuple.jl) |
|  | `T(1)` with an array type for `T` makes an array, and Julia throws a `MethodError`. | [ArrayTypeAsFunction.jl](ArrayTypeAsFunction.jl) |
|  | A `build` that works while a `collect` ends writes a wrong executable, and its answer has no error. | [BuildBesideCollect.jl](BuildBesideCollect.jl) |
|  | The call `Box(value)` without braces hides its value from the facts of a method. | [CallWithoutBraces.jl](CallWithoutBraces.jl) |
|  | Both servers name the same callers after an edit, with more forms than in `CallersOfBothServers.jl`. | [CallersOfMoreForms.jl](CallersOfMoreForms.jl) |
|  | A method with a closure and with a `new` that leaves a field empty stops all tests of the branch when the struct has a `maintains`. | [ClosureBesideEmptyField.jl](ClosureBesideEmptyField.jl) |
|  | A test that makes very deep folders leaves a process that never ends. | [DeepFolderOfTest.jl](DeepFolderOfTest.jl) |
|  | After a new name of a field, the answer names no test for an open use in a default value. | [DefaultValueWithOpenField.jl](DefaultValueWithOpenField.jl) |
|  | An `end` in the index of a value without a last index stops the compiler. | [EndInIndex.jl](EndInIndex.jl) |
|  | In a server, an `end` in an index of an own list does not find the method of `lastindex`. | [EndOfOwnList.jl](EndOfOwnList.jl) |
|  | `isequal` and `hash` of open values lose the edit when an own `==` has a type parameter. | [EqualKeysWithTypeParameter.jl](EqualKeysWithTypeParameter.jl) |
|  | `isequal` of open values stops all tests of the branch when an own `==` with a written result type has an error. | [EqualityWithResultTypeAndError.jl](EqualityWithResultTypeAndError.jl) |
|  | A function as a value never selects a method with a limit in the braces of a type, such as `Box{<:Real}`. | [FunctionValueWithOpenBraces.jl](FunctionValueWithOpenBraces.jl) |
|  | `hasmethod` and `hash` with an open value stop all tests of the branch when a method has a type that does not exist. | [HasMethodBesideMissingType.jl](HasMethodBesideMissingType.jl) |
|  | A space before the first line `# group motion.gl` makes `set` store nothing, without an error. | [IndentedGroupLine.jl](IndentedGroupLine.jl) |
|  | An instance that starts while a `collect` works loses its program. | [InstanceBesideCollect.jl](InstanceBesideCollect.jl) |
|  | A call with an open argument refuses an array for `Vector` or `Vector{<:Real}` with a `MethodError`. | [KnownArrayBesideOpenType.jl](KnownArrayBesideOpenType.jl) |
|  | A call with an open argument refuses a tuple for `Tuple` with a `MethodError`. | [KnownTupleBesideOpenType.jl](KnownTupleBesideOpenType.jl) |
|  | A `for` over an empty tuple stops the run, and in Julia the loop runs zero times. | [LoopOverEmptyTuple.jl](LoopOverEmptyTuple.jl) |
|  | A struct loses a field, and the answer names none of its open uses when the compiler knows one use. | [LostFieldWithKnownUse.jl](LostFieldWithKnownUse.jl) |
|  | A merge brings a definition with the old name of a field as a value, and the answer does not say so. | [LostTextInMerge.jl](LostTextInMerge.jl) |
|  | A call without a winner throws a `MethodError` that a `catch` takes, and Julia has a winner. | [MethodErrorBesideUnion.jl](MethodErrorBesideUnion.jl) |
|  | `string(a, b)` prints `a` before the program computes `b`. | [OrderOfPartsOfText.jl](OrderOfPartsOfText.jl) |
|  | `print` as a value stops all tests of the branch when an own `show` has an error. | [PrintAsValue.jl](PrintAsValue.jl) |
|  | `print` as a value with two values throws a `MethodError` that a `catch` takes, and Julia prints both. | [PrintAsValueWithMoreValues.jl](PrintAsValueWithMoreValues.jl) |
|  | A test that runs while a `collect` ends can get a wrong result, and the store keeps it. | [ResultBesideCollect.jl](ResultBesideCollect.jl) |
|  | A test keeps its old result after an edit adds a method that a function as a value selects. | [ResultKeptAfterNewMethod.jl](ResultKeptAfterNewMethod.jl) |
|  | A test keeps its old result after an edit adds the own `show` of a value that it prints. | [ResultKeptAfterNewShow.jl](ResultKeptAfterNewShow.jl) |
|  | A test keeps its old result after an edit adds a method for `Tuple{Vararg{Int}}`. | [ResultKeptForTupleOfEachLength.jl](ResultKeptForTupleOfEachLength.jl) |
|  | The answer of an edit does not say that a struct got two fields with one name. | [SameNamesOfFields.jl](SameNamesOfFields.jl) |
|  | `string` of an open value stops all tests of the branch when an own `show` has a type parameter. | [ShowWithTypeParameter.jl](ShowWithTypeParameter.jl) |
|  | `evaluate` shows `Tuple[(true, false)]` as `Tuple[(1, 0)]`. | [ShownArrayOfTuples.jl](ShownArrayOfTuples.jl) |
|  | A stop inside an index with `end` in a method with type parameters loses the edit. | [StopInIndexWithEnd.jl](StopInIndexWithEnd.jl) |
|  | An exact code throws a `MethodError` that a `catch` takes, and Julia gives a value or another exception. | [StopWithAWrongException.jl](StopWithAWrongException.jl) |
|  | A struct with a type parameter that holds a closure of the method goes to an open type, and no test of the branch runs. | [StructOfClosureInOpenValue.jl](StructOfClosureInOpenValue.jl) |
|  | Two methods with a type parameter, one for `Tuple` and one for another tuple type, lose the edit. | [TwoTupleMethodsWithParameter.jl](TwoTupleMethodsWithParameter.jl) |
|  | `typeof` of a tuple in an open value throws an exception that a `catch` takes. | [TypeOfTupleStopsTheRun.jl](TypeOfTupleStopsTheRun.jl) |
|  | An executable leaves out a method for a type that stands only in the braces of another type. | [TypeOnlyInBraces.jl](TypeOnlyInBraces.jl) |
|  | A method with a type in the braces of a union is right when a call gives the type parameter no type. It is the other side of the repair of 317. | [UnionBracesThatFit.jl](UnionBracesThatFit.jl) |
|  | A value of a `with` that does not fit in a method with type parameters loses the edit. | [ValueOfWith.jl](ValueOfWith.jl) |

## The test waits for a repair

| Fault | What it shows | Test file |
| --- | --- | --- |
| 36 | An instance can not call a closure of an older request that reads a field, such as `y -> y.size`. | [ClosureOfRequestWithField.jl](ClosureOfRequestWithField.jl) |
| 51 | The warnings of an exact code depend on the edits before. | [WarningAfterEdit.jl](WarningAfterEdit.jl) |
| 57 | The field `error_in` of a blocked test names a method without an error. | [NameOfBlockedTest.jl](NameOfBlockedTest.jl) |
| 58 | One text in 16 new branches gives two different answers. | [SameAnswerForOneText.jl](SameAnswerForOneText.jl) |
| 59 | A first start that somebody stops leaves a store that never starts again. | [FirstStartOfClone.jl](FirstStartOfClone.jl) |
| 94 | A value of an open type for a keyword with the type `Box` blocks each test that reaches the call, and no answer names the error. | [KeywordOfOpenType.jl](KeywordOfOpenType.jl) |
| 103 | `a, b = value` with one part: the `BoundsError` has the place `(2,)` in place of 2. | [BoundsErrorOfParts.jl](BoundsErrorOfParts.jl) |
| 109 | Two equal closures are not the same for `===` when two codes of one method made them. | [ClosureOfTwoCodes.jl](ClosureOfTwoCodes.jl) |
| 114 | `compare --reached-by` leaves out a new method with an error, although it blocks the test. A repair is on the branch `compare-reached-errors`. | [ReachedByWithError.jl](ReachedByWithError.jl) |
| 118 | `update` gives "database is locked" while other clients send edits. A repair is on the branch `fault-118`. | [UpdateBesideEdits.jl](UpdateBesideEdits.jl) |
| 121 | `nameof` of the type `Base.InvalidCharError{Char}` gives another symbol than Julia. | [NameOfCharacterError.jl](NameOfCharacterError.jl) |
| 123, 140 | An executable writes the internal names of the store in a message, such as `~hjklq4avaq` in place of `Point`. | [InternalNameInExecutable.jl](InternalNameInExecutable.jl) |
| 124 | `IOContext(io, …)` with an open `io`: the edit is lost. | [ContextOfOpenOutput.jl](ContextOfOpenOutput.jl) |
| 125 | A test and an executable of one program give two different texts of an index error. | [IndexTextWithOwnShow.jl](IndexTextWithOwnShow.jl) |
| 131 | A field of the type `Union{Integer,T}` gets the number `2.0`. Giulia throws a `MethodError`, and Julia changes the number. | [NumberInUnionOfParameter.jl](NumberInUnionOfParameter.jl) |
| 149 | `Crate{T}(value, others...)` finds no constructor. | [ListCallOfTypeParameter.jl](ListCallOfTypeParameter.jl) |
| 162 | An instance keeps a type as a value, and the struct gets one type parameter more. The kept type prints the same text, but `==` is false. The plan names it as a known limit. | [KeptTypeWithOtherParameters.jl](KeptTypeWithOtherParameters.jl) |
| 163 | `kind.size = 1` for a type throws a `FieldError`, and Julia throws an `ErrorException`. | [WriteIntoFieldOfType.jl](WriteIntoFieldOfType.jl) |
| 166 | The message of an uncaught `FieldError` in an executable cuts a long name in the middle of a character. | [CutTextInExecutable.jl](CutTextInExecutable.jl) |
| 169 | A method that calls itself with deeper and deeper types gets thousands of exact codes. `set` needs 37 s, or it uses all the memory. The plan names it as a known limit. | [DeeperTypesWithoutBound.jl](DeeperTypesWithoutBound.jl) |
| 175 | Two methods fit a call, and none of them wins. `set` gives no warning when a type parameter stands at two places of a method. The run stops correctly. | [WarningForMethodsWithTypeParameter.jl](WarningForMethodsWithTypeParameter.jl) |
| 247 | `test` and `explain` name a call of `%placed`, which no text has. | [PlacedCallInExplain.jl](PlacedCallInExplain.jl) |
| 261 | `entries[1] = (1, 2)` with `entries::Dict{Int,Vector{Int}}` ends the run: "the result of make_item(Vector, Any) is Vector{Int}, value gives Tuple{Int,Int}". Julia throws a `MethodError`, which `catch` takes. | [DictionaryValueWithOtherType.jl](DictionaryValueWithOtherType.jl) |
| 264 | A tuple converts its part by an own method that gives a value of another type. Giulia throws a `StackOverflowError` or a `MethodError`, and Julia throws a `TypeError`. | [OwnConvertOfValues.jl](OwnConvertOfValues.jl) |
| 265 | A key of a dictionary is not equal after `convert`. Giulia throws an `ArgumentError`, and Julia 1.12 throws a `TypeError`. | [OwnConvertOfValues.jl](OwnConvertOfValues.jl) |
| 266 | With `convert(::Type{V}, list::CellVector) where {V<:AbstractVector}` in the program, a field of the type `AbstractVector` takes no value of an open type: "the type AbstractVector as a value is not in the language yet". | [ConvertOfTheEditor.jl](ConvertOfTheEditor.jl) |
| 326 | A test of a good method of `+`, `-`, `*` or `/` waits for another method whose type is not in the language yet. | [OperatorBesideMissingType.jl](OperatorBesideMissingType.jl) |
| 328 | `Crate{T}(items...)` with a type parameter `T` ends the edit with a fault in the server. | [ListCallOfTypeParameter.jl](ListCallOfTypeParameter.jl) |
| 329 | A program defines a name of the library, such as `isspace`, and the library then has the own definition. `strip` gives another result than in Julia. | [OwnNameOfLibrary.jl](OwnNameOfLibrary.jl) |
| 331 | An open call of a function with the result type `Type{Int}` or `Val{:plan}` gives "a fault in the server" in place of the error of the limit, when `load` took two versions of the library. | [OpenCallWithTypeResult.jl](OpenCallWithTypeResult.jl) |
| 333 | `merge --only … --with-used` leaves definitions behind that a method with a type parameter uses, and it reports no error. `compare --reached-by` leaves the same ones out. | [ReachedThroughTypeParameter.jl](ReachedThroughTypeParameter.jl) |
| 334 | A new method of `Base.convert` is lost with "a fault in the server", when a tested method has a variable with this type. | [ConvertAfterTypedVariable.jl](ConvertAfterTypedVariable.jl) |
| 335 | `Own[value for value in values]` does not call an own `convert`, and the test stops. | [ListFromRuleWithConvert.jl](ListFromRuleWithConvert.jl) |
| 338 | `merge --only … --with-used` brings a struct without the method that calls its value, when the type of the value is open. The test stops in the target, and the answer has no error. | [CallableStructAfterMerge.jl](CallableStructAfterMerge.jl) |
| 339 | `Int[1] = 2` after a loop with a variable whose type grows ends the edit with "a fault in the server". `Int[1, 2] = 3` there, and each such place in a closure, goes in with no error, and LLVM refuses the code. | [TypedArrayAsPlaceAfterLoop.jl](TypedArrayAsPlaceAfterLoop.jl) |
| 340 | `merge --only … --with-used` does not look into a function that the target has. An own `isless`, `==` or method for fewer types that only this function calls stays behind, and the answer has no error. | [MergeIntoSharedFunction.jl](MergeIntoSharedFunction.jl) |
| 343 | A `local` in a loop or in a part of a `try` that gets a second value makes each use of a function, a constant or a struct with its name an error outside of the block. | [LocalWithNameOfThing.jl](LocalWithNameOfThing.jl) |
| 346 | The variable of a `for`, of a `catch`, or a variable that gets its value only in a `for`, a `while` or a `try` has the name of a constant, a function or a struct, and each use of the thing outside of the block is an error. | [BlockVariableWithNameOfThing.jl](BlockVariableWithNameOfThing.jl) |
| 377 | The edit refuses a method of an operator, of `getindex` or of `setproperty!` with `::Type{Int}`, and an exact call such as `registry[Int]` then runs the method for `DataType` without a word. | [ExactCallBesideRefusedMethod.jl](ExactCallBesideRefusedMethod.jl) |
| 379 | `range isa Tuple{Int,Int}` ends the edit with "a fault in the server" when a part of `range` is a number or `nothing`, as in `(1, 2)` on one path and `(nothing, nothing)` on the other. | [CheckOfTupleWithNothing.jl](CheckOfTupleWithNothing.jl) |

## Files that show no fault

These files look at a place where two changes meet, with many small programs.

- [CodeOfUnfinishedText.jl](CodeOfUnfinishedText.jl): `parse_code` on each start of ten texts, on texts without one character, and on long texts.
- [ConstantWithOwnConvert.jl](ConstantWithOwnConvert.jl): A computed constant whose type has an own method of `convert`.
- [ExecutableNeedsMethod.jl](ExecutableNeedsMethod.jl): 91 programs whose executable needs a method that only the run selects. `NEEDS="86 87"` runs only these programs. A complete run goes over the limit of the test runner.
- [ExecutableWithOpenTuple.jl](ExecutableWithOpenTuple.jl): A file of `giulia build` that makes such types.
- [FactsOfJoinedCycles.jl](FactsOfJoinedCycles.jl): `explain --facts` after random edits that join and cut cycles of calls, against a new server. `FIRST_SEED` and `SEEDS` choose the programs.
- [FactsOfSelectedMethods.jl](FactsOfSelectedMethods.jl): `explain --facts` of a method with a type parameter, for 302. `STEP=1` asks for all 216 programs.
- [InstanceWithOpenTuple.jl](InstanceWithOpenTuple.jl): An instance keeps tuples while the program gets new methods and while a `collect` runs.
- [ListOfUnionWithTuple.jl](ListOfUnionWithTuple.jl): 18 kinds of a list whose elements are a union with a tuple, while the struct in the tuple gets ten other forms.
- [MacroCallAfterEdits.jl](MacroCallAfterEdits.jl): 18 edits of a macro one after another, the same edits through git and merges, and each pair of 14 edits beside each other.
- [OpenTupleInPrograms.jl](OpenTupleInPrograms.jl): Caches, tables, events, closures and dictionaries whose types come from a tuple that only the run knows.
- [OperatorWithOpenTuple.jl](OperatorWithOpenTuple.jl): 108 expressions with operators whose arguments are tuples of an open type.
- [TypedNameInRequest.jl](TypedNameInRequest.jl): Requests to an instance that name a variable with a type, such as `table::Table`, against Julia.
- [UsesBehindError.jl](UsesBehindError.jl): `uses` of a method in 360 programs with an error, for 301.

## The programs

The folder [programs](programs) has the tools that make many programs and compare them with stock Julia. No test run starts them.

- [PlacePrograms.jl](programs/PlacePrograms.jl) and [TypePrograms.jl](programs/TypePrograms.jl) put values into places with a type. Some test files take programs from these two lists.
- [ConvertPrograms.jl](programs/ConvertPrograms.jl) has programs with own methods of `convert`, and [ClosurePrograms.jl](programs/ClosurePrograms.jl) has programs with a closure of a method in each kind of place.
- [RunPrograms.jl](programs/RunPrograms.jl) checks one of these lists and runs it. Its first comment has the command.
- [tupleparts](programs/tupleparts/README.md): calls that select a method by the types in a tuple.
- `selection`: calls that select a method by types with type parameters, unions and names of a tuple.
- `reach`: `uses --reached-by` and `merge --only`, each against an edit of the named thing.
- `compare`: the limits of the answer of `compare`.
- `locals`: `let`, `local` and names of variables in blocks.
- `instance`: closures that an instance keeps.

The Python tools take the file `giulia` of a build as an argument, with its folder `seed` beside it. They make a store in the folder for temporary files, so set `TMPDIR` to a folder on a disk.
