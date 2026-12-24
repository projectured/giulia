# What a `ReadException` prints. The rules of the reader are in the tests of `ReaderTest.gl`, and `LanguageComparison.jl` compares it with the parser of Julia.

@testset "the print of the errors of a text" begin
    exception = try
        read_definitions("x = 1")
    catch exception
        exception
    end
    @test exception isa ReadException && occursin("line 1: ", sprint(showerror, exception))
end
