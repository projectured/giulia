# Runs the tests. Each file also runs alone, in a process of its own:
#
#   julia --project test/runtests.jl                        all files
#   julia --project test/runtests.jl StoreTest BinderTest   two files

include("Setup.jl")

# The file that takes the longest comes first.
const TEST_FILES = ["ExplanationTest", "QuestionTest", "ProgramRunTest", "ManyAgentsTest", "SelfCompileTest", "ProofTest", "CollectTest", "LanguageServerTest",
                    "CodeTest", "LanguageTest", "CheckerTest", "ServerTest", "MergeTest", "BinderTest", "TestRunTest", "PrinterTest", "ReaderComparisonTest",
                    "StoreTest", "CheckedProgramTest", "MutationTest", "NamesTest", "DocumentationTest", "ReaderTest"]

# These tests say which functions an edit compiles. They hold when no function is copied into another.
const FILES_WITHOUT_COPIES = ["BinderTest", "CheckedProgramTest", "CheckerTest", "CodeTest", "CollectTest", "ManyAgentsTest", "MergeTest", "MutationTest",
                              "ProgramRunTest", "ProofTest", "ServerTest", "StoreTest", "TestRunTest"]

const CHOSEN_FILES = isempty(ARGS) ? TEST_FILES : ARGS
issetequal(TEST_FILES, chopsuffix.(filter(endswith("Test.jl"), readdir(@__DIR__)), ".jl")) || error("the list of the test files is not the one of the folder")
issubset(CHOSEN_FILES, TEST_FILES) || error("the test files are $(join(TEST_FILES, ", "))")

# `verbose` prints the time of each file, so that a slow test is seen.
@testset verbose = true "Giulia" begin
    for name in CHOSEN_FILES
        withenv("GIULIA_SETTINGS" => name in FILES_WITHOUT_COPIES ? "copy limit=0" : nothing) do
            include("$name.jl")
        end
    end
end
