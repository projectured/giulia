# The programs of the tests in Giulia: the files of each one, and the run of its tests in a server.

load_helpers("NewServerUse")

const TEST_ROOT = dirname(@__DIR__)

read_project_file(name) = read(joinpath(TEST_ROOT, name), String)

"The files that a list of the project names, in their order. In a program of tests, a file of the tests uses only the files before it."
list_files(list) = filter(!isempty, readlines(joinpath(TEST_ROOT, list)))

"""
A program of tests: its branch, its files in their order, which a file in `test/` names, and how many new values are between two searches for free memory. A
search reads the whole stack, so the program that fills the stack searches seldom. The compiler makes many values, and searches as often as the language
program would double the time of its tests.
"""
const TEST_PROGRAMS = [
    (; branch = "tests", files = list_files("test/groups"), search_each = 1_000_000),
    (; branch = "language-tests", files = list_files("test/language-groups"), search_each = 100),
    (; branch = "full-stack-tests", files = list_files("test/full-stack-groups"), search_each = 1_000_000)]

"""
The programs with the tests of the server: those that call it with the words of a command, and those that run a program in it. Both hold the whole server. They start with one
branch that has it, so the store checks and compiles it one time. In two branches that start empty, equal functions have other numbers and other code.
"""
const SERVER_TEST_PROGRAMS = [
    (; branch = "server-tests", files = list_files("test/server-groups"), search_each = 1_000_000),
    (; branch = "program-tests", files = list_files("test/program-groups"), search_each = 1_000_000)]

"""
The files with the tests of the reader, the printer and the names, which `ReaderProgramTest.jl` runs. `TestProgramTest.jl` runs each other test of the first
program, because both together need more than one file can use. Each part checks the whole compiler, so more parts make all files together cost more.
"""
const READER_TEST_FILES = ["test/ReaderTest.gl", "test/PrinterTest.gl", "test/MacroTest.gl", "test/NamesTest.gl", "test/ParseCodeTest.gl"]

"The files of a program that fit a condition, or that are no file with tests: the compiler and the helpers."
keep_test_files(is_kept, program) = (; program..., files = filter(name -> !endswith(name, "Test.gl") || is_kept(name), program.files))

"The number of the program in the answer of a command, as a text, or `0` when the answer has none."
read_program_number(answer) = something(match(r"\"program\": (\d+)", answer), ("0",))[1]

"The count of the tests in the files of the folder `test` of a program."
count_giulia_tests(program) =
    sum(count(startswith("function test_"), eachline(joinpath(TEST_ROOT, name))) for name in program.files if startswith(name, "test/"))

"""
Give some files to a new branch of a store, each as a group. The branch starts with the program of the branch `base`. The files of the compiler and of the server use each other, so they go in one edit. An edit runs
the tests that it reaches, so an edit for each other file keeps each command short. Each edit names the program of the last answer, because nobody else changes
the branch. `limit` is the most seconds of an edit. Return what is wrong as texts.
"""
function give_files(send, branch, names; base = "main", limit = 120)
    problems = String[]
    code, answer = send("branch", branch, base)
    code == 0 || push!(problems, "the store makes no branch $branch")
    program = read_program_number(answer)
    function give(name, text, group...)
        code, answer = send("set", branch, "--from", program, group..., "--whole"; input = text, limit)
        program = read_program_number(answer)
        # A test with an error can not run, and the answer of the edit names the error.
        code == 0 && occursin("\"errors\": [], ", answer) || push!(problems, "$name has errors: $answer")
    end
    sources = filter(!startswith("test/"), names)
    isempty(sources) || give("the compiler", join("# group $name\n\n$(read_project_file(name))\n" for name in sources))
    foreach(name -> give(name, read_project_file(name), name), setdiff(names, sources))
    return problems
end

"Run the tests of a branch that has a program of tests. Return the answer when a test does not pass or has no result, or `nothing`."
function find_wrong_answer(send, branch, program)
    code, answer = send("test", branch)
    found = match(r"^\{\"passed\": (\d+)", answer)
    return code == 0 && found !== nothing && parse(Int, found[1]) == count_giulia_tests(program) ? nothing : answer
end

"Give a program of tests to its branch, and run its tests. Return what is wrong as texts, with the reasons of the first tests that do not pass."
function find_branch_problems(send, program; options...)
    problems = give_files(send, program.branch, program.files; options...)
    answer = find_wrong_answer(send, program.branch, program)
    answer === nothing && return problems
    push!(problems, "the program has $(count_giulia_tests(program)) tests, and the answer is $answer")
    for found in Iterators.take(eachmatch(r"\{\"test\": \"([^\"]+)\"", answer), 5)
        push!(problems, "why $(found[1]) does not pass: $(last(send("explain", program.branch, found[1])))")
    end
    return problems
end

"The problems of a program of tests in a new store."
find_test_problems(program) = mktempdir() do folder
    with_new_server(send -> find_branch_problems(send, program), folder; search_each = string(program.search_each))
end

"The problems of the server in a branch of a new store, and then those of each program of `SERVER_TEST_PROGRAMS`, whose branch starts with it."
find_server_problems() = mktempdir() do folder
    with_new_server(folder; search_each = string(first(SERVER_TEST_PROGRAMS).search_each)) do send
        problems = give_files(send, "server", list_files("server/groups"))
        return [problems, (find_branch_problems(send, (; program..., files = filter(startswith("test/"), program.files)); base = "server") for program in SERVER_TEST_PROGRAMS)...]
    end
end

"Check that a branch has no problem, and show each one."
function check_branch(branch, problems)
    @testset "the branch $branch" begin
        @test isempty(problems)
        foreach(problem -> @info("the branch $branch", Text(problem)), problems)
    end
end

"Check that each test of some programs passes. The programs do not use each other, so they run at the same time."
test_programs(programs) = foreach((program, problems) -> check_branch(program.branch, problems), programs, asyncmap(find_test_problems, programs))

"Check that each test of the server passes."
test_server_programs() = foreach(check_branch, ["server"; [program.branch for program in SERVER_TEST_PROGRAMS]], find_server_problems())
