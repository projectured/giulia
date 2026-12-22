# The test files, and the process that runs one of them.

# The file that takes the longest comes first.
const TEST_FILES = ["CloneTest", "SeedTest", "ExplanationTest", "QuestionTest", "ProgramRunTest", "WorkersTest", "ManyAgentsTest", "FaultsTest", "CloneErrorTest", "SelfCompileTest", "ProofTest",
                    "CollectTest", "LanguageServerTest", "CodeTest", "LanguageTest", "CheckerTest", "QueryTest", "WholeTextTest", "ServerTest", "MergeTest", "BinderTest",
                    "SaveTest", "LoadTest", "TestRunTest", "PrinterTest", "ReaderComparisonTest", "LibraryTest", "StoreTest", "CheckedProgramTest", "MutationTest",
                    "NamesTest", "DocumentationTest", "ReaderTest", "NewServerTest", "HolderTest", "BuildTest", "RequestTest", "InstanceTest",
                    "InstanceCommandTest", "InstanceComparisonTest", "MeasureProgramTest", "MeasureTableTest"]

# These tests say which functions an edit compiles. They hold when no function is copied into another.
const FILES_WITHOUT_COPIES = ["BinderTest", "CheckedProgramTest", "CheckerTest", "CodeTest", "CollectTest", "ManyAgentsTest", "MergeTest", "MutationTest",
                              "ProgramRunTest", "ProofTest", "ServerTest", "StoreTest", "TestRunTest"]

issetequal(TEST_FILES, chopsuffix.(filter(endswith("Test.jl"), readdir(@__DIR__)), ".jl")) || error("the list of the test files is not the one of the folder")

"Stop the command when a name is no test file and no path of a file."
function check_names(names)
    for name in names
        name in TEST_FILES || isfile(name) || (println(stderr, "there is no test file $name. The test files are $(join(TEST_FILES, ", "))"); exit(2))
    end
end

"The job that runs a test file. `project` is the folder of Giulia, or of a copy of it, and `arguments` are those of `run-test-file.jl` after the path."
function make_test_job(name, arguments...; project = dirname(@__DIR__))
    folder = joinpath(project, "test")
    path = name in TEST_FILES ? joinpath(folder, "$name.jl") : name
    command = `$(make_julia_command(project)) $(joinpath(folder, "run-test-file.jl")) $path $arguments`
    return Job(name, addenv(command, "GIULIA_SETTINGS" => name in FILES_WITHOUT_COPIES ? "copy limit=0" : nothing))
end
