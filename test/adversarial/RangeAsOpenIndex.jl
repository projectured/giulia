# Fault 134, on the branch own-lists-ranges (55fe93790). A range is an index of a tuple, or a range with a step is an index of a text, and only the run knows the values. Julia gives
# `(1, 2)` and "ac". Giulia throws a `MethodError`, which a `catch` takes, so the program goes on another way than in Julia. With an array as the index, the run ends with "Giulia has no
# `getindex` of … yet, and Julia has one", which no `catch` takes.
# The test takes the result of Julia, and also the end of the run with the message. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/RangeAsOpenIndex.jl

load_helpers("GitUse", "LibraryComparison", "NewServerUse")

@testset "a range as an index of a value whose type only the run knows" begin
    program = """
        function get_open(value)::Any
            return value
        end

        function has_method_error(items, index)
            try
                value = items[index]
                return value === nothing
            catch exception
                return exception isa MethodError
            end
        end
        """
    cases = [
        "tuple" => "(1, 2, 3)" => "1:2",
        "tuple_step" => "(1, 2, 3)" => "1:2:3",
        "tuple_each" => "(1, 2, 3)" => "eachindex([1, 2])",
        "text_step" => "\"abc\"" => "1:2:3",
        "text_back" => "\"abc\"" => "3:-1:1",
        # These hold today: an array as the index ends the run, and a range of an array and of a text gives its value.
        "tuple_array" => "(1, 2, 3)" => "[1, 2]",
        "array" => "[1, 2, 3]" => "1:2",
        "text" => "\"abc\"" => "1:2",
    ]
    tests = join("function test_$name()\n    return !has_method_error(get_open($items), get_open($index))\nend\n" for (name, (items, index)) in cases)
    mktempdir() do folder
        git(folder, "init", "-q", "-b", "main")
        cp(LIBRARY_FOLDER, joinpath(folder, "library"))
        commit_folder(folder)
        mktempdir() do store
            with_new_server(store) do send
                @test first(send("load", joinpath(folder, "library"), "library")) == 0
                send("branch", "work", "library")
                code, answer = send("set", "work", "--all"; input = program * "\n" * tests)
                @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
                _, answer = send("test", "work", "--all")
                for (name, (items, index)) in cases
                    @testset "$items with the index $index" begin
                        @test !contains(answer, "{\"test\": \"test_$name()\", \"outcome\": \"failed\"")
                    end
                end
            end
        end
    end
end
