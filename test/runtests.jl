# Julia needs more time to optimize the code of the tests than this code needs to run.
Base.Experimental.@compiler_options optimize = 0

using Giulia
using Giulia: CodeError, Compiler, CompilerInJulia, FunctionCheck, FunctionDefinition, MergeException, ReadException, Resolutions,
              StoreException, StructDefinition, check_slot!, find_ancestors, find_reached_slots, get_program_number, get_slot_number!,
              make_signature_input
using Random: MersenneTwister, shuffle
using Test

include("Example.jl")
include("NamedProgram.jl")
include("JuliaComparison.jl")
include("MachineCode.jl")
include("RandomProgram.jl")

# `verbose` prints the time of each file, so that a slow test is seen.
@testset verbose = true "Giulia" begin
    include("DocumentationTest.jl")
    include("ReaderTest.jl")
    # These tests say which functions an edit compiles. They hold when no function is copied into another.
    ENV["GIULIA_SETTINGS"] = "copy limit=0"
    include("CheckerTest.jl")
    include("CheckedProgramTest.jl")
    include("MutationTest.jl")
    include("StoreTest.jl")
    include("MergeTest.jl")
    include("CodeTest.jl")
    include("TestRunTest.jl")
    include("ServerTest.jl")
    include("BinderTest.jl")
    include("ProofTest.jl")
    include("ProgramRunTest.jl")
    include("CollectTest.jl")
    include("ManyAgentsTest.jl")
    delete!(ENV, "GIULIA_SETTINGS")
    include("ReaderComparisonTest.jl")
    include("LanguageRun.jl")
    include("LanguageTest.jl")
    include("PrinterTest.jl")
    include("LanguageServerTest.jl")
    include("CompilerFaults.jl")
    include("ExplanationTest.jl")
    include("SelfCompileTest.jl")
    include("NamesTest.jl")
    include("QuestionTest.jl")
end
