# Fault 329, found on main 4390470ac. A program defines a name that the library has too. In Julia, the program then has a function or a type of its own, and `Base` does not change. In a store that already has
# the library, the definition takes the thing of the library, and the edit has no error and no warning for a function:
#
# - An own `isspace(character::Char)` changes the `strip` of the library. The same is so for a helper of the library that Julia does not have, such as `make_part(String, Int, Int)`.
# - An own `count(items)` becomes one more method of the `count` of the library. A call with a `Vector{Bool}` then selects the method of the library.
# - An own `struct Event` takes the place of the one of the library, whose methods get errors, and whose constructors stay.
#
# When the program is there first and the library comes with a merge, both things stay, and each program has the results of Julia. This is decision 56: a use holds the number of its thing, so a function of the
# library and an own function can have the same name. The test runs each program in both orders and asks for the results of Julia. The order with the library first fails until the repair. The names of the
# library are in `programs/library-names.txt`:
#
#   julia --project test/runtests.jl test/adversarial/OwnNameOfLibrary.jl

load_helpers("GitUse", "LibraryComparison", "NewServerUse")

# The name of the own thing, the program, and the count of its tests. Each test gives `true` in stock Julia, which the first test set checks.
const OWN_NAMES = [
    ("a function of Julia", """
        function isspace(character::Char)::Bool
            return character == ' '
        end

        function test_own()
            return !isspace('\\t')
        end

        function test_strip()
            return strip("\\ta ") == "a"
        end
        """, 2),
    ("a helper of the library that Julia does not have", """
        function make_part(text::String, first::Int, last::Int)
            return string("part ", first, " to ", last, " of ", text)
        end

        function test_own()
            return make_part("plan", 1, 2) == "part 1 to 2 of plan"
        end

        function test_strip()
            return strip(" a ") == "a"
        end
        """, 2),
    ("a function without types", """
        function count(items)
            return length(items)
        end

        function test_own()
            return count([true, false, true]) == 3
        end
        """, 1),
    ("a function for the same types", """
        function sign(number::Int)::Int
            if number < 0
                return -1
            end
            return 1
        end

        function test_own()
            return sign(0) == 1
        end

        function test_compare()
            return cmp("plan", "plan") == 0
        end
        """, 2),
    ("a struct that Julia does not export", """
        struct Event
            name::String
            time::Float64
        end

        function test_own()
            event = Event("start", 1.5)
            return string(event.name, " at ", event.time) == "start at 1.5"
        end
        """, 1),
    ("a struct that Julia exports", """
        mutable struct Timer
            seconds::Float64
        end

        function test_own()
            return Timer(2.5).seconds == 2.5
        end
        """, 1)]

@testset "stock Julia takes an own name: $title" for (title, text, count) in OWN_NAMES
    space = Module()
    include_string(space, text)
    tests = filter(name -> startswith(string(name), "test_"), names(space; all = true))
    @test length(tests) == count
    @test all(name -> Base.invokelatest(getglobal(space, name)), tests)
end

"Give each program to a store before the library and after it."
function compare_orders(folder, send)
    @test first(send("load", joinpath(folder, "library"), "library")) == 0
    for (index, (title, text, count)) in enumerate(OWN_NAMES)
        all_pass(branch) = contains(last(send("test", branch, "--all")), "\"passed\": $count, \"problems\": []")
        @testset "the program comes first: $title" begin
            send("branch", "before-$index", "main")
            @test first(send("set", "before-$index", "program.gl"; input = text)) == 0
            code, answer = send("merge", "library", "before-$index")
            @test code == 0
            @test contains(answer, "\"same_names\": [[")
            @test all_pass("before-$index")
        end
        @testset "the library comes first: $title" begin
            send("branch", "after-$index", "library")
            code, answer = send("set", "after-$index", "program.gl", "--all"; input = text)
            @test code == 0 && contains(answer, "\"errors\": []")
            @test all_pass("after-$index")
        end
    end
end

@testset "a program has a name that the library has too" begin
    mktempdir() do folder
        git(folder, "init", "-q", "-b", "main")
        cp(LIBRARY_FOLDER, joinpath(folder, "library"))
        commit_folder(folder)
        mktempdir(store -> with_new_server(send -> compare_orders(folder, send), store))
    end
end
