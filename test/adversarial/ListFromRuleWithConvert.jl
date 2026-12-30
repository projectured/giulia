# Fault 335, found on main 4390470ac. A list from a rule with a type, as in `Own[value for value in values]`, does not call an own method of `Base.convert`. The test stops with "no method changes a value of Int64 into Own",
# although the program has this method. `Own[value]` and `push!` call it. Stock Julia gives the list. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ListFromRuleWithConvert.jl

load_helpers("NewServerUse")

const CONVERT_PROGRAM = """
    struct Own
        size::Int
    end

    function Base.convert(::Type{Own}, size::Int)::Own
        return Own(size)
    end

    function hide(value)::Any
        return value
    end

    function change(::Type{T}, values) where {T}
        return T[value for value in values]
    end

    function test_one_value()
        return Own[hide(3)][1].size == 3
    end

    function test_known_values()
        return Own[value for value in [3]][1].size == 3
    end

    function test_open_values()
        return Own[value for value in hide([3])][1].size == 3
    end

    function test_type_parameter()
        return change(Own, [3])[1].size == 3
    end

    function test_condition()
        return Own[value for value in hide([3, 4]) if value > 3][1].size == 4
    end
    """
const LIST_TESTS = ["test_one_value", "test_known_values", "test_open_values", "test_type_parameter", "test_condition"]

@testset "a list from a rule calls an own `convert`" begin
    space = Module()
    include_string(space, CONVERT_PROGRAM)
    @test all(name -> Base.invokelatest(getglobal(space, Symbol(name))), LIST_TESTS)
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = CONVERT_PROGRAM)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            for name in LIST_TESTS
                @testset "$name" begin
                    @test !contains(answer, "{\"test\": \"$name()\"")
                end
            end
        end
    end
end
