# The tests of the compiler in Giulia: their program runs its tests in a branch of its own. The tests of the language are in `LanguageProgramTest.jl`.

load_helpers("TestPrograms")

@testset "the program of the compiler has each file of the compiler" begin
    @test filter(startswith("compiler/"), list_files(first(TEST_PROGRAMS).list)) == ["compiler/$name.gl" for name in CompilerInJulia.FILES]
end

test_programs(TEST_PROGRAMS[1:1])
