# The tests in Giulia: each program of tests runs its tests in a branch of its own.

load_helpers("NewServerUse")

const TEST_ROOT = dirname(@__DIR__)

"""
A program of tests: its branch, the file in `test/` that names its files in their order, and how many new values are between two searches for free memory. A
search reads the whole stack, so the program that fills the stack searches seldom. The compiler makes many values, and searches as often as the language
program would double the time of its tests.
"""
const TEST_PROGRAMS = [
    (; branch = "tests", list = "groups", search_each = 1_000_000),
    (; branch = "language-tests", list = "language-groups", search_each = 100),
    (; branch = "full-stack-tests", list = "full-stack-groups", search_each = 1_000_000)]

read_file(name) = read(joinpath(TEST_ROOT, name), String)

"The files of a program of tests, in their order: a file of the tests uses only the files before it."
list_files(program) = filter(!isempty, readlines(joinpath(TEST_ROOT, "test", program.list)))

"The count of the tests in the files of the folder `test` of a program."
count_giulia_tests(program) = sum(count(startswith("function test_"), eachline(joinpath(TEST_ROOT, name))) for name in list_files(program) if startswith(name, "test/"))

"Give a program of tests to its branch in a new store, and run its tests. Return what is wrong as texts."
find_test_problems(program) = mktempdir() do folder
    problems = String[]
    with_new_server(folder; search_each = string(program.search_each)) do send
        first(send("branch", program.branch, "main")) == 0 || push!(problems, "the store makes no branch")
        # An edit runs the tests that it reaches, so an edit for each file keeps each command short. The files of the compiler use each other.
        function give(name, text, group...)
            code, answer = send("set", program.branch, group..., "--whole"; input = text)
            # A test with an error can not run, and the answer of the edit names the error.
            code == 0 && occursin("\"errors\": [], ", answer) || push!(problems, "$name has errors: $answer")
        end
        is_compiler = startswith("compiler/")
        give("the compiler", join("# group $name\n\n$(read_file(name))\n" for name in filter(is_compiler, list_files(program))))
        foreach(name -> give(name, read_file(name), name), filter(!is_compiler, list_files(program)))
        code, answer = send("test", program.branch)
        code == 0 || push!(problems, answer)
        for found in Iterators.take(eachmatch(r"\{\"test\": \"([^\"]+)\"", answer), 5)
            push!(problems, "why $(found[1]) does not pass: $(last(send("explain", program.branch, found[1])))")
        end
        found = match(r"^\{\"passed\": (\d+)", answer)
        count = count_giulia_tests(program)
        found !== nothing && parse(Int, found[1]) == count || push!(problems, "the program has $count tests, and another count passed")
    end
    return problems
end

@testset "the program of the compiler has each file of the compiler" begin
    @test filter(startswith("compiler/"), list_files(first(TEST_PROGRAMS))) == ["compiler/$name.gl" for name in CompilerInJulia.FILES]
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
