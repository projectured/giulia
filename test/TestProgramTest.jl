# The tests in Giulia: each program of tests runs its tests in a branch of its own.

load_helpers("TestPrograms")

@testset "the program of the compiler has each file of the compiler" begin
    @test filter(startswith("compiler/"), list_files(first(TEST_PROGRAMS).list)) == ["compiler/$name.gl" for name in CompilerInJulia.FILES]
end

# The programs do not use each other, so they run at the same time.
@testset "the tests in Giulia" begin
    for (program, problems) in zip(TEST_PROGRAMS, asyncmap(find_test_problems, TEST_PROGRAMS))
        @testset "the branch $(program.branch)" begin
            @test isempty(problems)
            foreach(problem -> @info("the branch $(program.branch)", Text(problem)), problems)
        end
    end
end
