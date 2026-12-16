# The tests of the prototype, unchanged, with the new compiler, and then the tests of the new compiler alone.
using Giulia
using Giulia: NewCompiler, compile_signature!
using Random: MersenneTwister, shuffle
using Test

include("../../test/runtests.jl")

@testset verbose = true "the compiler in its own language" begin
    include("ReaderComparisonTest.jl")
    include("SubsetTest.jl")
    include("QuestionTest.jl")
end
