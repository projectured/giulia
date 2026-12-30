# The tests of the compiler in Giulia, without those of `ReaderProgramTest.jl`: their program runs its tests in a branch of its own. The tests of the language are in
# `LanguageProgramTest.jl`.

load_helpers("PreparedStore")

@testset "the program of the compiler has each file of the compiler and each file of the reader tests" begin
    files = first(TEST_PROGRAMS).files
    @test filter(startswith("compiler/"), files) == ["compiler/$name.gl" for name in CompilerInJulia.FILES]
    @test READER_TEST_FILES ⊆ files
end

test_programs_after_server([keep_test_files(!in(READER_TEST_FILES), first(TEST_PROGRAMS))])
