using Giulia
using Giulia: CodeError, FunctionCheck, FunctionDefinition, ReadException, StructDefinition, check_slot!
using Random: MersenneTwister, shuffle
using Test

include("Example.jl")
include("JuliaComparison.jl")

@testset "Giulia" begin
    include("ReaderTest.jl")
    include("CheckerTest.jl")
    include("MutationTest.jl")
end
