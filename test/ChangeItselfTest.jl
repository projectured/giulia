# The example `change-itself.gl`: a program changes itself, goes back, and starts with its new version the next time. `ExampleTest` has the other examples. This one needs a store with the compiler.

load_helpers("LanguageRun", "ProgramEditUse")

@testset "a program changes itself, goes back, and starts with its new version the next time" begin
    mktempdir() do folder
        path = joinpath(folder, "change-itself")
        build_from_prepared_store(joinpath(folder, "store"), path; branch = "prepared-tests", program = read_project_file("example/change-itself.gl"), start = "main()")
        # No server works now.
        outputs = [read(`$path`, String) for _ in 1:2]
        find_numbers(pattern) = [[parse(Int, found[1]) for found in eachmatch(pattern, output)] for output in outputs]
        @test find_numbers(r"^  The number is (\d+)\.$"m) == [[0, 1, 0, 1], [1, 2, 1, 2]]
        versions = find_numbers(r" version (\d+)")
        (old, new), (next_old, next_new) = versions
        @test versions == [[old, new, old, new, new], [next_old, next_new, next_old, next_new, next_new]]
        @test old < new == next_old < next_new
    end
end

"The command of the README that brings the compiler into the branch `main`."
const README_COMMAND = only(filter(startswith("~/store/giulia merge giulia-compiler "), readlines(joinpath(dirname(@__DIR__), "example", "README.md"))))

const README_NAMES = setdiff(split(split(README_COMMAND, " --only ")[2]), ["--with-used"])

@testset "without the compiler in the program, the error for $name names the command of the README" for name in README_NAMES
    command = replace(README_COMMAND, "~/store/" => "", " main " => " <branch> ")
    messages = [message for (_, _, message) in find_errors(ask_about("function f()\n    return $name()\nend\n"))]
    @test messages == ["there is no function or struct $name; `$command` brings it into a branch"]
end

@testset "the command of the README brings each function of the compiler that the example calls" begin
    offered = [found[1] for found in eachmatch(r"\"(\w+)\"", match(r"const NAMES_FOR_PROGRAMS = \[.*?\]"s, read_project_file("server/ParserBranch.gl")).match)]
    called = unique(found[1] for found in eachmatch(r"\b(\w+_program\w*)\(", read_project_file("example/change-itself.gl")))
    @test length(called) == 4 && issubset(called, README_NAMES) && issubset(README_NAMES, offered)
end
