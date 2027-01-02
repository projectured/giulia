# The test files, and the process that runs one of them.

# The files start in this order: the one that takes the longest with 8 processes comes first, so that no long file starts near the end of a
# run. A new file takes the place of its time. `KeptBoundTest` starts later than its time says, so that it does not run beside `KeptAnswerTest`: each one can
# use 5,000 MB.
const TEST_FILES = ["CloneTest", "LanguageTest", "TestProgramTest", "ServerProgramTest", "ServerEditProgramTest", "ServerGitProgramTest", "ServerSaveProgramTest", "ServerStoreProgramTest", "ServerInstanceProgramTest", "ServerExecutableProgramTest", "NewServerTest", "WorkersTest", "InstanceCommandTest", "BinderTest",
                    "SelfCompileTest", "PatternTest", "PatternCharacterTest", "TaskTest", "ThreadTest", "RandomTest", "FileTest", "StreamTest", "OutsideTest", "LibraryOutsideTest", "StructConstantTest", "CommandTest", "ProcessTest", "ProcessServerTest", "SocketTest", "MonitorTest", "TestFolderTest", "TestInputTest", "TaskLibraryTest", "ClosureTest", "SearchThreadsTest", "OpenArenasTest", "ArenaTest", "ArenaReportTest", "ArenaInstanceTest", "DefaultClosureTest", "ListClosureTest", "OperatorValueTest", "LanguageListTest", "ClosureFieldTest", "ClosurePlaceTest", "ClosurePlaceTypeTest", "StructCheckTest", "TupleTest", "NamedTupleTest", "OpenTupleTest", "OpenPlaceTest", "ShortTupleTest", "TupleTypeTest", "TupleTypeUseTest", "TupleSelectionTest", "NamedTupleMapTest", "OpenPartTest", "OpenPartTypeTest", "ListArrayTest", "ListArgumentTest", "ListPushTest", "ListConstructorTest", "ListKeywordTest", "KeywordValueTest", "ExceptionFieldTest", "TypeParameterTest", "InstanceTest", "MemorySearchTest", "NearRowTest", "OldValueTest", "QuestionTest", "ProofTest", "KeptAnswerTest", "LanguageServerTest", "LanguageProgramTest", "FaultsTest", "EmptyFieldTest", "FieldNameTest", "FieldNumberTest", "OpenNameTest", "PropertyTest", "OwnPropertyTest", "TypeQuestionTest", "FieldNameServerTest", "ListCallServerTest", "TypeQuestionServerTest", "OpenFieldTest", "OpenOperationTest", "HashTest", "IterateTest", "JoinedLoopTest", "SimpleFormTest", "WrittenSymbolTest", "FormMemoryTest", "TypeParameterFormTest", "NumberParameterTest", "GeneralCodeTest", "PrecompileLineTest", "MadeTypeTest", "MadeTypeCallTest", "TypeListTest", "MadeTypeDescriptionTest", "WrittenTupleTest", "ComputedTypeTest", "ComputedNamesTest", "CallWithoutEndTest", "TypeSelectionTest", "AddressMethodTest", "NamedTupleSelectionTest", "ValTest", "OpenStructTest", "StructIdentityTest", "UnionValueTest", "HiddenComparisonTest", "GeneralConditionTest", "ProgramRunTest", "StopTest", "TypeParameterServerTest", "GeneralAnswerServerTest", "CodeTest", "KeptBoundTest", "KeptCycleTest",
                    "MergeTest", "BuildTest", "KeptBuildTest", "ExecutableTaskTest", "EndTest", "FaultPlaceTest", "MissingFormTest", "PrintTest", "WriteTest", "ShowTest", "TextOrderTest", "TextLengthTest", "OpenArrayTest", "ArrayTypeTest", "DictionaryTypeTest", "VariableTypeTest", "TestAssignmentTest", "ShowErrorTest", "OwnPrintTest", "OwnComparisonTest", "SmallFormTest", "AbstractArrayTest", "ManyAgentsTest", "CollectTest", "VersionTest", "ExplanationTest", "LiveProfileTest", "ProfileTest", "PrependedItemsTest", "SeveralAddedItemsTest", "DeepCopyStructTest",
                    "ReaderProgramTest", "MeasureProgramTest", "InstanceComparisonTest", "ReaderComparisonTest", "RandomReaderTest", "RuleReaderTest", "PrinterTest", "CheckedProgramTest", "LoadTest", "CalledTypeTest", "CalledTypeListTest", "RunPartTest", "PartialTypeCallTest", "LongListCallTest", "ArgumentPartsTest", "LateReadTest", "RandomLateReadTest", "CalledTypeServerTest", "LoadServerTest", "GitBranchTest", "BranchRuleTest", "InvokeParameterTest", "MethodQuestionTest", "MethodQuestionServerTest", "RandomMethodTest", "TypeValueTest", "TypeParameterListTest",
                    "HolderTest", "TestRunTest", "LateCodeTest", "ServerTest", "WholeTextTest", "QueryTest", "SmallMergeTest", "SavedOriginsTest", "RequestEndTest", "CollectBesideRunTest", "StoreFormTest", "OwnStoreTest", "ProgramEditTest", "ProgramEditComparisonTest", "ProgramEditAgentsTest", "ProgramChangeTest", "ProgramQuestionTest", "ReachedErrorTest", "FirstCallTest", "MadeTypeChangeTest", "FieldNameChangeTest", "ClosureChangeTest", "StructChangeTest", "ProgramBuildTest", "ProgramBranchTest", "ChangeItselfTest", "RunCodeTest", "RunCodeProgramTest", "RunCodeBuildTest", "RunCodeStoreTest", "NewValueTest", "MacroServerTest", "ParseCodeTest", "CodeWriterTest", "ParserMergeTest", "WrittenCodeTest", "ScopedValueTest", "ComputedConstantTest", "StoreTest", "CheckerTest", "SeedTest", "CompareTest", "TypeParameterReachTest", "CallableStructMergeTest", "ReachedMethodMergeTest", "MergedEditTest",
                    "SaveTest", "CloneErrorTest", "SeedBlocksTest", "ExampleTest", "OperationServerTest", "ShortFormServerTest", "BlockValueTest", "JumpTest", "LetValueTest", "CodeValueTest", "GraphemeTest", "GrowingTypeTest", "PlaceOrderTest", "ChainOrderTest", "FunctionTypeServerTest", "ScopedValueServerTest", "ComputedConstantServerTest", "NumberTextTest", "OpenNumberTextTest", "NumberBaseTest", "GeneratorTest", "GeneratorTextTest", "GeneratorErrorTest", "GeneratorValueTest", "GeneratorPairTest", "IterateListTest", "UnusedNameTest", "ComputedItemsTest", "CommonItemsTest", "JoinedSetTest", "NumberSumTest", "FoldTest", "PlainFoldTest", "OwnFoldTest", "PowerTest", "LogTest", "LogProgramTest", "AngleFunctionTest", "LanguageMeaningTest", "FunctionTypeTest", "NumberKeywordTest", "LibraryTest", "GuideTest", "CollectionFunctionTest", "LowBitsTest", "UnionMemberTest", "VersionNumberTest", "MissingTest", "MissingLibraryTest", "EmptyUnionTest", "CharacterCategoryTest", "MemoryKindTest", "LibraryFunctionTest", "TypeFieldTest", "FieldPlaceTest", "StructFunctionTest", "ShortFormTest", "ValueTypeTest", "SignTest", "ArrayLibraryTest", "EmptyPlaceTest", "ArrayAddressTest", "SimilarTest", "CopyingTest", "CollectionLibraryTest", "ConversionTest", "ByteTextTest", "ByteBufferTest", "ByteWriteTest", "ReadCharacterTest", "ConvertTest", "ConvertEditTest", "ConvertLibraryTest", "ConvertedPartTest", "ConstructorConvertTest", "ConvertPlaceTest", "SmallFunctionTest", "OrderFunctionTest", "OrderValueTest", "OrderKeywordTest", "OrderComparisonTest", "NumberFunctionTest", "TypeFunctionTest", "TextPartTest", "TextValueTest", "TextFunctionTest", "JoinedTextTest", "OwnTextTest", "ListPartTest", "FlagListTest", "IteratorFunctionTest", "NumberRangeTest", "ReverseLoopTest", "IteratorSizeTest", "CollectionSizeTest", "OtherCollectionSizeTest", "SystemCollectionSizeTest", "AddedItemsTest", "FloatRangeTest", "DeepCopyTest", "EqualValueTest", "EncodingFunctionTest", "EscapeFunctionTest", "OperatorFunctionTest", "NewestMethodTest", "ComposedPrintTest", "OwnCollectionTest", "OwnEntryTest", "RangeFormTest", "RangeTypeTest", "ClockTest", "DateTest", "DateTextTest", "PartFunctionTest", "ListLibraryTest", "RangeLibraryTest", "ListRuleTest", "SetLibraryTest", "SetUseTest", "DictionaryTest", "DictionaryUseTest", "DictionaryErrorTest", "PairTest", "MatrixLibraryTest", "MatrixPlaceTest", "MatrixItemsTest", "MatrixRandomTest", "MatrixFormTest", "MatrixRowTest", "CartesianIndexTest", "JoinedListTest", "JoinedValueTest", "JoinedPlaceTest", "DottedCallTest", "DottedUseTest", "DottedCheckTest", "CompactPrintTest", "ReprContextTest", "ExecutableSlotsTest", "WaitingCallsTest", "KeeperTest", "WindowTest", "QueueTest", "MeasureTableTest", "LandTest", "RequestTest", "DocumentationTest", "ReaderTest", "NamesTest"]

# Each file of the folder `adversarial` is a test file too, with the name `adversarial/<Name>`. Its README says what belongs there.
const ADVERSARIAL_FILES = "adversarial/" .* chopsuffix.(filter(endswith(".jl"), readdir(joinpath(@__DIR__, "adversarial"))), ".jl")
append!(TEST_FILES, ADVERSARIAL_FILES)

# These tests say which functions an edit compiles. They hold when no function is copied into another. `RunCodeBuildTest` and `NewValueTest` compile most of the compiler as a program under test. Without
# copies, LLVM needs fewer instructions for them, and what the tests check does not change.
const FILES_WITHOUT_COPIES = ["BinderTest", "CheckedProgramTest", "CheckerTest", "CodeTest", "CollectTest", "ManyAgentsTest", "MergeTest",
                              "NewValueTest", "ProgramRunTest", "ProofTest", "RunCodeProgramTest", "RunCodeBuildTest", "ServerTest", "StoreTest", "TestRunTest"]

# A run without a name and without a part leaves these files to GitHub, which runs all files at each land. They cost much, and most of them test a part
# that few branches change. The testing guide says which branch runs one of them by its name before its land.
const FILES_ONLY_ON_GITHUB = ["CloneTest", "TestProgramTest", "ReaderProgramTest", "LanguageProgramTest", "BuildTest", "ProfileTest", "ProofTest", "KeptAnswerTest", "KeptBoundTest", "CollectTest",
                              "ManyAgentsTest", "InstanceComparisonTest", "ReaderComparisonTest", "CheckedProgramTest", "FaultsTest",
                              "ServerEditProgramTest", "ServerGitProgramTest", "ServerSaveProgramTest", "ServerStoreProgramTest", "ServerInstanceProgramTest", "ServerExecutableProgramTest"]
append!(FILES_ONLY_ON_GITHUB, ADVERSARIAL_FILES)
const LOCAL_FILES = setdiff(TEST_FILES, FILES_ONLY_ON_GITHUB)

# The files that can use more memory than the others, in MB. These files hold the program of the whole compiler, which grows with the compiler. The calls that find the answers about it
# leave much more memory than the program holds: 2,945 MB and 102 MB in one call. So the files find them in parts (`ask_about_large`), and their peaks are 1,790 to 3,160 MB.
const MEMORY_OF_FILES = Dict("KeptAnswerTest" => 5000, "KeptBoundTest" => 5000, "QuestionTest" => 4500, "SelfCompileTest" => 5000)

issetequal(setdiff(TEST_FILES, ADVERSARIAL_FILES), chopsuffix.(filter(endswith("Test.jl"), readdir(@__DIR__)), ".jl")) || error("the list of the test files is not the one of the folder")

# The instructions in user mode that one test file can use, and the larger limit of some files. Only the owner changes these numbers. They hold for the processor
# and the versions of Julia and of LLVM of the machine that measured them, an AMD Ryzen AI Max+ 395, and a change of one of them measures them again.
const INSTRUCTION_LIMIT = 429 * 10^9
const INSTRUCTIONS_OF_FILES = Dict("CloneTest" => 490 * 10^9)
# The instructions that the prepared store can cost, which belong to no test file. Only the owner changes this number too.
const STORE_INSTRUCTION_LIMIT = 700 * 10^9

format_number(number) = replace(string(number), r"(?<=\d)(?=(\d{3})+$)" => ",")
format_instructions(instructions) = "$(format_number(round(Int, instructions / 10^9))) G instructions"

"The share of the limit of a file that a count of instructions is, for example `8 % of the limit`."
format_share(name, instructions) = "$(round(Int, 100 * instructions / get(INSTRUCTIONS_OF_FILES, name, INSTRUCTION_LIMIT))) % of the limit"

"The sum of the instructions of all results, for the last line of a run, or an empty text when this machine can not count. No limit belongs to it."
function describe_sum(results)
    any(result -> result.instructions === nothing, results) && return ""
    return ", " * format_instructions(sum(result -> result.instructions, results))
end

"Stop the command when a name is no test file and no path of a file."
function check_names(names)
    for name in names
        name in TEST_FILES || isfile(name) || (println(stderr, "there is no test file $name. The test files are $(join(TEST_FILES, ", "))"); exit(2))
    end
end

"""
The files that the test command runs: the named files, or all of them, and of these the ones of the part. Without a name and a part, it is `LOCAL_FILES`,
because an agent waits for this run. The files that copy the prepared store are in one part, because each machine makes a store of its own. Together they are about half of the work of a
part, so this part gets half as many of the other files as each other part.
"""
function choose_files(names, part)
    isempty(part) && return isempty(names) ? LOCAL_FILES : names
    files = isempty(names) ? TEST_FILES : names
    store_files = filter(uses_prepared_store, files)
    isempty(store_files) && return select_part(files, part)
    number, count = read_part(files, part)
    store_part = mod1(findfirst(==(first(store_files)), files), count)
    turns = [repeat(setdiff(1:count, store_part), 2); store_part]
    chosen = [name for (index, name) in enumerate(setdiff(files, store_files)) if turns[mod1(index, length(turns))] == number]
    return number == store_part ? put_apart(store_files, chosen) : chosen
end

"""
The files with a prepared store and other files in one list, with three others behind each one while there are enough. The server of such a file runs its tests in as many processes as
the machine has processors. So four such files at the same time slow each other down, and a test can reach the end of its time.
"""
function put_apart(store_files, others)
    files, left = String[], copy(others)
    for name in store_files
        push!(files, name)
        append!(files, splice!(left, 1:min(3, length(left))))
    end
    return append!(files, left)
end

"Whether a test file copies the prepared store."
uses_prepared_store(name) = loads_helper(get_test_path(name), "PreparedStore")

"The path of a test file, or of a file that is not a part of the tests."
get_test_path(name, folder = @__DIR__) = name in TEST_FILES ? joinpath(folder, "$name.jl") : name

"Whether a file loads a helper file, also through other helper files."
function loads_helper(path, helper, seen = Set{String}())
    isfile(path) || return false
    names = (name[1] for call in eachmatch(r"load_helpers\(([^)]*)\)", read(path, String)) for name in eachmatch(r"\"(\w+)\"", call[1]))
    return any(names) do name
        name in seen && return false
        push!(seen, name)
        return name == helper || loads_helper(joinpath(@__DIR__, "$name.jl"), helper, seen)
    end
end

"""
Build the server in a process of its own, and show the time and the cost of the build, which belong to no test file. Return the path of the server, or
`nothing` when it has no build. Then each file that needs the server builds it and shows the error.
"""
function build_test_server()
    folder = joinpath(dirname(@__DIR__), "build")
    (; fault, output, time, instructions) =
        run_job(Job("the server", `$(make_julia_command()) --threads=$(find_process_count()) $(joinpath(dirname(@__DIR__), "server", "build.jl")) $folder`);
                time_limit = 180, memory_limit = 6 * 2^30)
    println("the server: ", isempty(fault) ? "" : "$fault, ", round(time; digits = 1), " s", instructions === nothing ? "" : ", $(format_instructions(instructions))")
    isempty(fault) && return joinpath(folder, "giulia")
    show_output(output)
    return nothing
end

"Whether a test file copies the store with the merge of the compiler into a program."
uses_merge_store(name) = loads_helper(get_test_path(name), "PreparedMerge")

"""
Make a store in a process of its own, when it is not there for the files of now, and show its cost, which belongs to no test file. Return the count of its instructions, or `nothing` when this machine can not
count. `name` is the folder of the store in `build`, `helper` is the helper file with the store, and `settings` are those of the compiler. The folder of the store keeps the count of the run that made it. When this
process fails, the first test file that needs the store makes it and shows the error.
"""
function prepare_store(name, helper, title, server; limit = nothing, settings = nothing, time_limit)
    script, count_path = joinpath(@__DIR__, "prepare-store.jl"), joinpath(dirname(@__DIR__), "build", name, "instructions")
    (; fault, output, time, instructions) =
        run_job(Job("the store", addenv(`$(make_julia_command()) $script $helper`, "GIULIA_SETTINGS" => settings, "GIULIA_TEST_SERVER" => server)); time_limit, memory_limit = 3500 * 2^20)
    # The script removes the count of an older store.
    isfile(count_path) || !isempty(fault) || instructions === nothing || write(count_path, string(instructions))
    count = isfile(count_path) ? parse(Int, read(count_path, String)) : nothing
    println(title, ": ", isempty(fault) ? "" : "$fault, ", round(time; digits = 1), " s", count === nothing ? "" : ", made with $(format_instructions(count))",
            count === nothing || limit === nothing ? "" : ", $(round(Int, 100 * count / limit)) % of the limit")
    isempty(fault) || show_output(output)
    return count
end

"Make the prepared store with the server. Return whether it is within its limit, which also holds for a later run."
function prepare_test_store(server; time_limit)
    count = prepare_store("store", "PreparedStore", "the store with the server", server; limit = STORE_INSTRUCTION_LIMIT, time_limit)
    return count === nothing || count <= STORE_INSTRUCTION_LIMIT
end

"Make the store with the merge of the compiler into a program. `RunCodeProgramTest` makes the same merge, so the limit of this file holds for it."
prepare_merge_store(server; time_limit) = prepare_store("merge-store", "PreparedMerge", "the store with the merge", server; settings = choose_settings("RunCodeBuildTest"), time_limit)

"The settings of the compiler for a test file."
choose_settings(name) = name in FILES_WITHOUT_COPIES ? "copy limit=0" : nothing

"""
The job that runs a test file. `project` is the folder of Giulia, or of a copy of it, and `arguments` are those of `run-test-file.jl` after the path. `server`
is the path of the server of this project, or `nothing` when the file builds it.
"""
function make_test_job(name, arguments...; project = dirname(@__DIR__), server = nothing)
    folder = joinpath(project, "test")
    command = `$(make_julia_command(project)) $(joinpath(folder, "run-test-file.jl")) $(get_test_path(name, folder)) $arguments`
    return Job(name, addenv(command, "GIULIA_SETTINGS" => choose_settings(name), "GIULIA_TEST_SERVER" => server);
               own_memory = get(MEMORY_OF_FILES, name, 0) * 2^20, own_instructions = get(INSTRUCTIONS_OF_FILES, name, 0))
end
