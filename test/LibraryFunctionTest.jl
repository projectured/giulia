# The library of Giulia, the program in the folder `library/`: a store loads it, a program takes it, and its functions give what those of Julia give.

load_helpers("GitUse", "LibraryComparison", "NewServerUse")

# A program that has a function with a name of the library.
const OWN_PROGRAM = """
function max(a::Int, b::Int)
    return 1000 * a + b
end

function test_own_max()
    return max(1, 2) == 1002
end
"""
"An edit that calls the function `max` of the program, that of the library, and other functions of the library."
make_mixed_test(own, other) = """
function test_mixed()
    return $own(1, 2) == 1002 && $other(1, 2) == 2 && startswith("hanoi", "ha") && join(["a", "b"], ", ") == "a, b"
end

# A kind of value that the library can not take yet is an error, and never a wrong result: the bytes 192 and 128
# are a character with the code point 0, whose UTF-8 is one byte.
function test_character_without_text()
    character = String(copy([UInt8(192), UInt8(128)]))[1]
    try
        repeat(character, 2)
    catch exception
        return exception isa ErrorException
    end
    return false
end
"""

@testset "the library" begin
    @testset "each function has a comparison, and gives what the function of Julia gives" begin
        @test allunique(describe_call.(LIBRARY_CALLS))
        @test symdiff(list_library_methods(), describe_call.(LIBRARY_CALLS)) == []
        result = compare_library_calls(MersenneTwister(1), 100)
        @test result.different == 0
        characters = compare_characters()
        @test !characters.is_different && characters.changes > 3000
        @test result.calls == 100 * length(LIBRARY_CALLS) && result.thrown > 50
    end

    @testset "a store loads the library, and a program with a function of an equal name takes it" begin
        mktempdir() do folder
            git(folder, "init", "-q", "-b", "main")
            cp(LIBRARY_FOLDER, joinpath(folder, "library"))
            commit_folder(folder)
            mktempdir() do store
                with_new_server(store; seed = 1) do send
                    ask(arguments...; input = "") = last(send(arguments...; input))
                    @test ask("load", joinpath(folder, "library"), "library") == make_load_answer(2, 1; branch = "library")
                    # The folder has what `giulia save` writes.
                    ask("save", "library", joinpath(folder, "library"))
                    @test git(folder, "status", "--porcelain") == ""

                    ask("set", "main"; input = OWN_PROGRAM)
                    answer = ask("merge", "library", "main")
                    names = match(r"\"same_names\": \[\[\"(max[₀-₉]+)\", \"(max[₀-₉]+)\"\]\]", answer)
                    @test contains(answer, "\"errors\": []") && names !== nothing
                    # A name that means two functions is an error, and with its number it is one of them.
                    @test contains(ask("set", "main"; input = make_mixed_test("max", "max")), "more than one thing has the name max: $(names[1]), $(names[2])")
                    own = match(r"return (max[₀-₉]+)", ask("show", "main", "test_own_max"))[1]
                    other = only(setdiff(names, [own]))
                    @test contains(ask("set", "main"; input = make_mixed_test(own, other)), "\"tests\": {\"passed\": 3, \"problems\": [], \"blocked\": []")
                end
            end
        end
    end
end
