# Julia needs more time to optimize the code of the tests than this code needs to run.
Base.Experimental.@compiler_options optimize = 0

using Giulia
using Giulia: Changes, CodeError, FunctionCheck, FunctionDefinition, MergeException, ReadException, StoreException,
              StructDefinition, check_slot!, find_ancestors, find_reached_slots, get_program_number, get_slot_number!,
              make_signature_input
using Random: MersenneTwister, shuffle
using Test

# The folder with the tests of the reader and of the checker. The bridge has its own, because its language is larger.
isdefined(@__MODULE__, :LANGUAGE_TESTS) || const LANGUAGE_TESTS = @__DIR__

# The words of two messages that name what the language has. The larger language has more.
const EQUAL_TYPES, TOP_LEVEL_FORMS = LANGUAGE_TESTS == (@__DIR__) ? ("two Int or two Bool", "`struct` and `function`") :
                                                                    ("two numbers, two Bool or two texts", "`struct`, `function` and `const`")

include("Example.jl")
include("JuliaComparison.jl")
include("MachineCode.jl")
include("RandomProgram.jl")

# `verbose` prints the time of each file, so that a slow test is seen.
@testset verbose = true "Giulia" begin
    include("DocumentationTest.jl")
    include(joinpath(LANGUAGE_TESTS, "ReaderTest.jl"))
    include(joinpath(LANGUAGE_TESTS, "CheckerTest.jl"))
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
