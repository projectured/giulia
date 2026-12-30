# Fault 57. The field `error_in` of a blocked test names a method that has no error. Decision 57 says that an agent reads and edits only definitions, so the walk to an error ends at a
# definition with an error. Two programs give another name, on main 6cfc33d2 too:
#
# 1. The error is in `find_second(x::T, y)`, and `error_in` names `find_first(Any, Any)`. The list `errors` has no error of `find_first`. The method calls itself, so its own
#    slot is its obstacle.
# 2. `error_in` names the made slot `default find_first(Any) where {Item}`, and not the definition `find_first(Any, Any)`.
#
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/NameOfBlockedTest.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

"The slots with an error, and the name that `error_in` gives for each blocked test."
function find_error_names(program)
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test code == 0
            slots = [String(name[1]) for name in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\"", answer)]
            _, answer = send("test", "main", "--all")
            return slots, [String(name[1]) for name in eachmatch(r"\"error_in\": \"([^\"]*)\"", answer)]
        end
    end
end

@testset "a blocked test names the method with the error, and not a method that calls itself before it" begin
    slots, names = find_error_names("""
        struct Item
            size::Int
        end

        function find_first(x::T, y = find_second(x)) where {T}
            before = find_first(Item(1))
            return 1
        end

        function find_second(x::T, y = 1)::Any where {T}
            return missing_function(x)
        end

        function test_first()
            find_first(1)
            return true
        end
        """)
    @test slots == ["find_second(Any, Any)"]
    @test names == ["find_second(Any, Any)"]
end

@testset "a blocked test names a definition, and not a slot that the compiler makes for default values" begin
    slots, names = find_error_names("""
        struct Item
            size::Int
        end

        function find_first(x::T, y::Int = 1) where {T}
            before = find_first(Item(1))
            return 1
        end

        function test_first()
            find_first(1)
            return true
        end
        """)
    @test slots == ["find_first(Any, Int)"]
    @test length(names) == 1 && !startswith(names[1], "default ")
end
