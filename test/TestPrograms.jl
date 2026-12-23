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

# Seconds for an edit with all files of the compiler and of the server, which a machine with much other work can need.
const EDIT_LIMIT = 120

read_project_file(name) = read(joinpath(TEST_ROOT, name), String)

"The files that a list of the project names, in their order. In a program of tests, a file of the tests uses only the files before it."
list_files(list) = filter(!isempty, readlines(joinpath(TEST_ROOT, list)))

"The count of the tests in the files of the folder `test` of a program."
count_giulia_tests(program) =
    sum(count(startswith("function test_"), eachline(joinpath(TEST_ROOT, name))) for name in list_files(program.list) if startswith(name, "test/"))

"""
Give some files to a new branch of a store, each as a group. The files of the compiler and of the server use each other, so they go in one edit. An edit runs the
tests that it reaches, so an edit for each other file keeps each command short. Return what is wrong as texts.
"""
function give_files(send, branch, names)
    problems = String[]
    function give(name, text, group...)
        code, answer = send("set", branch, group..., "--whole"; input = text, limit = EDIT_LIMIT)
        # A test with an error can not run, and the answer of the edit names the error.
        code == 0 && occursin("\"errors\": [], ", answer) || push!(problems, "$name has errors: $answer")
    end
    first(send("branch", branch, "main")) == 0 || push!(problems, "the store makes no branch $branch")
    is_test = startswith("test/")
    give("the compiler", join("# group $name\n\n$(read_project_file(name))\n" for name in filter(!is_test, names)))
    foreach(name -> give(name, read_project_file(name), name), filter(is_test, names))
    return problems
end

"Run the tests of a branch that has a program of tests. Return what is wrong as texts, with the reasons of the first tests that do not pass."
function run_giulia_tests(send, branch, program)
    problems = String[]
    code, answer = send("test", branch)
    code == 0 || push!(problems, answer)
    for found in Iterators.take(eachmatch(r"\{\"test\": \"([^\"]+)\"", answer), 5)
        push!(problems, "why $(found[1]) does not pass: $(last(send("explain", branch, found[1])))")
    end
    found, count = match(r"^\{\"passed\": (\d+)", answer), count_giulia_tests(program)
    found !== nothing && parse(Int, found[1]) == count || push!(problems, "the program has $count tests, and another count passed")
    return problems
end

"Give a program of tests to its branch in a new store of a server, and run its tests. Return what is wrong as texts. `server` is the path of the server."
find_test_problems(program; server = get_server_program()) = mktempdir() do folder
    with_new_server(folder; server, search_each = string(program.search_each)) do send
        problems = give_files(send, program.branch, list_files(program.list))
        return append!(problems, run_giulia_tests(send, program.branch, program))
    end
end
