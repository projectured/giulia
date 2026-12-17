# The tests of the store, the server and the programs that run, with the new compiler, and then the tests of the new compiler alone.
using Giulia
using Giulia: CompilerInJulia, NewCompiler
using Random: MersenneTwister, shuffle
using Test

const LANGUAGE_TESTS = @__DIR__

# The tests of the first compiler say which functions an edit compiles. They hold when no function is copied into another.
ENV["GIULIA_SETTINGS"] = "copy limit=0"
include("../../test/runtests.jl")
delete!(ENV, "GIULIA_SETTINGS")

@testset verbose = true "the compiler in its own language" begin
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
