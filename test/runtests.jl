# Julia needs more time to optimize the code of the tests than this code needs to run.
Base.Experimental.@compiler_options optimize = 0

using Giulia
using Giulia: Changes, CodeError, FunctionCheck, FunctionDefinition, MergeException, ReadException, StoreException,
              StructDefinition, check_slot!, find_ancestors, find_reached_slots, get_program_number, get_slot_number!,
              make_signature_input
using Random: MersenneTwister, shuffle
using Test

include("Example.jl")
include("JuliaComparison.jl")
include("MachineCode.jl")
include("RandomProgram.jl")

# `verbose` prints the time of each file, so that a slow test is seen.
@testset verbose = true "Giulia" begin
    include("DocumentationTest.jl")
    include("ReaderTest.jl")
    include("CheckerTest.jl")
    include("CheckedProgramTest.jl")
    include("MutationTest.jl")
    include("StoreTest.jl")
    include("MergeTest.jl")
    include("CodeTest.jl")
    include("TestRunTest.jl")
    include("ServerTest.jl")
    include("ProofTest.jl")
    include("ProgramRunTest.jl")
    include("CollectTest.jl")
    include("ManyAgentsTest.jl")
end
