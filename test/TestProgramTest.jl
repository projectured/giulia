# The tests in Giulia: the program of `test/groups`, which is the compiler without a store, the helpers and the tests, runs its tests in a server.

load_helpers("NewServerUse")

const TEST_ROOT = dirname(@__DIR__)

"The files of the program of the tests, in their order."
list_test_program_files() = filter(!isempty, readlines(joinpath(TEST_ROOT, "test", "groups")))

"The text of the program of the tests, with the line of its group before each file, as a clone writes the branch `server`."
read_test_program() = join("# group $name\n\n$(read(joinpath(TEST_ROOT, name), String))\n" for name in list_test_program_files())

"The count of the tests in the files of the folder `test`."
count_giulia_tests() = sum(count(line -> startswith(line, "function test_"), readlines(joinpath(TEST_ROOT, name)))
                           for name in list_test_program_files() if startswith(name, "test/"))

@testset "the tests in Giulia" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("branch", "tests", "main")) == 0
            code, answer = send("set", "tests", "--whole"; input = read_test_program())
            # A test with an error can not run, and the answer of the edit names the error.
            is_correct = code == 0 && occursin("\"errors\": [], ", answer)
            @test is_correct
            is_correct || @info "the program of the tests" Text(answer)
            code, answer = send("test", "tests")
            @test code == 0
            if code != 0
                @info "the tests in Giulia" Text(answer)
                for found in Iterators.take(eachmatch(r"\{\"test\": \"([^\"]+)\"", answer), 5)
                    @info "why $(found[1]) does not pass" Text(last(send("explain", "tests", found[1])))
                end
            end
            found = match(r"^\{\"passed\": (\d+)", answer)
            @test found !== nothing && parse(Int, found[1]) == count_giulia_tests()
        end
    end
end
