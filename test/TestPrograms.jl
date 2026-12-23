# The programs of the tests in Giulia: the files of each one, and the run of its tests in a server.

load_helpers("NewServerUse")

const TEST_ROOT = dirname(@__DIR__)

"""
A program of tests: its branch, the file in `test/` that names its files in their order, and how many new values are between two searches for free memory. A
search reads the whole stack, so the program that fills the stack searches seldom. The compiler makes many values, and searches as often as the language
program would double the time of its tests.
"""
const TEST_PROGRAMS = [
    (; branch = "tests", list = "test/groups", search_each = 1_000_000),
    (; branch = "language-tests", list = "test/language-groups", search_each = 100),
    (; branch = "full-stack-tests", list = "test/full-stack-groups", search_each = 1_000_000)]

read_project_file(name) = read(joinpath(TEST_ROOT, name), String)

"The files that a list of the project names, in their order. In a program of tests, a file of the tests uses only the files before it."
list_files(list) = filter(!isempty, readlines(joinpath(TEST_ROOT, list)))

"The number of the program in the answer of a command, as a text, or `0` when the answer has none."
read_program_number(answer) = something(match(r"\"program\": (\d+)", answer), ("0",))[1]

"The count of the tests in the files of the folder `test` of a program."
count_giulia_tests(program) =
    sum(count(startswith("function test_"), eachline(joinpath(TEST_ROOT, name))) for name in list_files(program.list) if startswith(name, "test/"))

"""
Give some files to a new branch of a store, each as a group. The files of the compiler and of the server use each other, so they go in one edit. An edit runs
the tests that it reaches, so an edit for each other file keeps each command short. Each edit names the program of the last answer, because nobody else changes
the branch. `limit` is the most seconds of an edit. Return what is wrong as texts.
"""
function give_files(send, branch, names; limit = 30)
    problems = String[]
    code, answer = send("branch", branch, "main")
    code == 0 || push!(problems, "the store makes no branch $branch")
    program = read_program_number(answer)
    function give(name, text, group...)
        code, answer = send("set", branch, "--from", program, group..., "--whole"; input = text, limit)
        program = read_program_number(answer)
        # A test with an error can not run, and the answer of the edit names the error.
        code == 0 && occursin("\"errors\": [], ", answer) || push!(problems, "$name has errors: $answer")
    end
    is_test = startswith("test/")
    give("the compiler", join("# group $name\n\n$(read_project_file(name))\n" for name in filter(!is_test, names)))
    foreach(name -> give(name, read_project_file(name), name), filter(is_test, names))
    return problems
end

"Run the tests of a branch that has a program of tests. Return the answer when a test does not pass or has no result, or `nothing`."
function find_wrong_answer(send, branch, program)
    code, answer = send("test", branch)
    found = match(r"^\{\"passed\": (\d+)", answer)
    return code == 0 && found !== nothing && parse(Int, found[1]) == count_giulia_tests(program) ? nothing : answer
end

"Give a program of tests to its branch in a new store, and run its tests. Return what is wrong as texts, with the reasons of the first tests that do not pass."
find_test_problems(program) = mktempdir() do folder
    with_new_server(folder; search_each = string(program.search_each)) do send
        problems = give_files(send, program.branch, list_files(program.list))
        answer = find_wrong_answer(send, program.branch, program)
        answer === nothing && return problems
        push!(problems, "the program has $(count_giulia_tests(program)) tests, and the answer is $answer")
        for found in Iterators.take(eachmatch(r"\{\"test\": \"([^\"]+)\"", answer), 5)
            push!(problems, "why $(found[1]) does not pass: $(last(send("explain", program.branch, found[1])))")
        end
        return problems
    end
end

"Check that each test of some programs passes. The programs do not use each other, so they run at the same time."
function test_programs(programs)
    @testset "the branch $(program.branch)" for (program, problems) in zip(programs, asyncmap(find_test_problems, programs))
        @test isempty(problems)
        foreach(problem -> @info("the branch $(program.branch)", Text(problem)), problems)
    end
end
