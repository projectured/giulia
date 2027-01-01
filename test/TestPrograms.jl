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
The programs with the tests of the server: those that call it with the words of a command, and those that run a program in it. Both hold the whole server.
"""
const SERVER_TEST_PROGRAMS = [
    (; branch = "server-tests", files = list_files("test/server-groups"), search_each = 1_000_000),
    (; branch = "program-tests", files = list_files("test/program-groups"), search_each = 1_000_000)]

"""
The files with the tests of the reader, the printer and the names, which `ReaderProgramTest.jl` runs. `TestProgramTest.jl` runs each other test of the first
program, so that the two run at the same time.
"""
const READER_TEST_FILES = ["test/ReaderTest.gl", "test/PrinterTest.gl", "test/MacroTest.gl", "test/NamesTest.gl", "test/ParseCodeTest.gl"]

"The files of a program that fit a condition, or that are no file with tests: the compiler and the helpers."
keep_test_files(is_kept, program) = (; program..., files = filter(name -> !endswith(name, "Test.gl") || is_kept(name), program.files))

"""
The test files that run the program `server-tests`, each with the last file of its part. One file can not run all of these tests under its limit. The parts follow each other in
`test/server-groups`.
"""
const SERVER_TEST_PARTS = ["ServerProgramTest" => "test/KeptResultTest.gl", "ServerEditProgramTest" => "test/ComputedConstantServerTest.gl", "ServerGitProgramTest" => "test/BranchRuleTest.gl",
                           "ServerSaveProgramTest" => "test/FaultPlaceTest.gl", "ServerStoreProgramTest" => "test/HolderTest.gl", "ServerInstanceProgramTest" => "test/OwnOperationTest.gl",
                           "ServerExecutableProgramTest" => "test/WaitingCallsTest.gl"]

"""
The part whose tests measure the memory of a server. Its server searches for free memory as the one of an agent: seldom, and without the settings of `Setup.jl`. A test can not change this,
because its own server is a copy of its process. So the 12 files of this part run without the check of the memory (`GIULIA_CHECK_MEMORY`), and the Julia tests of these files have this check.
They must stay until a run in Giulia has it for these files too.
"""
const MEASURED_PART = "ServerStoreProgramTest"

"The part of the program `server-tests` that a test file runs, without the files of the server. A file of a part before it gives only its helpers, because a file with tests can use them."
function choose_server_part(name)
    program = first(SERVER_TEST_PROGRAMS)
    files = filter(startswith("test/"), program.files)
    number = findfirst(part -> first(part) == name, SERVER_TEST_PARTS)
    find_end(part) = findfirst(==(last(part)), files)
    helper_count = number == 1 ? 0 : find_end(SERVER_TEST_PARTS[number-1])
    search_each = name == MEASURED_PART ? nothing : program.search_each
    return (; program..., files = files[1:find_end(SERVER_TEST_PARTS[number])], helpers = files[1:helper_count], search_each)
end

"The files of a program that give only their helpers."
list_helper_files(program) = get(program, :helpers, String[])

"The text of a file without its tests, or an empty text when it has nothing else. The title of a last section that has only tests goes away too, because a comment needs a definition below it."
function read_helpers(name)
    text = replace(read_project_file(name), r"^(?:#[^\n]*\n)*function test_\w+\(\)\n.*?^end\n"ms => "")
    text = replace(text, r"(?:^(?:#[^\n]*)?\n)+\z"m => "")
    return occursin(r"^(?:function|const|struct|mutable struct|abstract type|primitive type) "m, text) ? text : ""
end

"The number of the program in the answer of a command, as a text, or `0` when the answer has none."
read_program_number(answer) = something(match(r"\"program\": (\d+)", answer), ("0",))[1]

"The count of the tests that a program runs, from its files in the folder `test`."
count_giulia_tests(program) =
    sum(count(startswith("function test_"), eachline(joinpath(TEST_ROOT, name))) for name in setdiff(program.files, list_helper_files(program)) if startswith(name, "test/"))

"""
Give some files to a new branch of a store, each as a group. The branch starts with the program of the branch `base`. The files of the compiler and of the server use each other, so they go in one edit. An edit runs
the tests that it reaches, so an edit for each other file keeps each command short. Each edit names the program of the last answer, because nobody else changes
the branch. A file in `helpers` gives no tests. `limit` is the most seconds of an edit. Return what is wrong as texts.
"""
function give_files(send, branch, names; base = "main", helpers = String[], limit = 120)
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
    for name in setdiff(names, sources)
        text = name in helpers ? read_helpers(name) : read_project_file(name)
        text == "" || give(name, text, name)
    end
    return problems
end

"Run the tests of a branch that has a program of tests. Return the answer when a test does not pass or has no result, or `nothing`."
function find_wrong_answer(send, branch, program)
    code, answer = send("test", branch)
    found = match(r"^\{\"passed\": (\d+)", answer)
    return code == 0 && found !== nothing && parse(Int, found[1]) == count_giulia_tests(program) ? nothing : answer
end

"Why a test does not pass, as the command `explain` says it. On a busy machine this command can need more than its time, and then the text says so."
function explain_test(send, branch, test)
    try
        return last(send("explain", branch, test))
    catch exception
        exception isa ErrorException || rethrow()
        return exception.msg
    end
end

"Give a program of tests to its branch, and run its tests. Return what is wrong as texts, with the outcomes and the reasons of the first tests that do not pass."
function find_branch_problems(send, program; options...)
    problems = give_files(send, program.branch, program.files; helpers = list_helper_files(program), options...)
    answer = find_wrong_answer(send, program.branch, program)
    answer === nothing && return problems
    push!(problems, "the program has $(count_giulia_tests(program)) tests, and the answer is $answer")
    wrong_tests = collect(Iterators.take(eachmatch(r"\{\"test\": \"([^\"]+)\", \"outcome\": \"(\w+)\"", answer), 5))
    # The runner shows only the start of a long line, so each outcome has a line of its own, and the reason has as many lines as it needs.
    foreach(found -> push!(problems, "$(found[1]): $(found[2])"), wrong_tests)
    foreach(found -> push!(problems, "why $(found[1]) does not pass:\n$(break_lines(explain_test(send, program.branch, found[1])))"), wrong_tests)
    return problems
end

"A text with a new line behind each 180 characters of a longer line."
break_lines(text) = join((join(part) for line in split(text, '\n') for part in Iterators.partition(line, 180)), "\n")

"The problems of a program of tests in a new store."
find_test_problems(program) = mktempdir() do folder
    with_new_server(send -> find_branch_problems(send, program), folder; search_each = string(program.search_each))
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
