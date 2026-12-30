# `invoke` runs a method whose argument is a tuple type with a `Vararg`, the value is a tuple literal, and only the run knows whether it fits: `invoke(count_all,
# Tuple{Tuple{Vararg{Int}}}, (value, 2))` with a `value` of an open type (fault 375). The result is the one of Julia, or an error of the edit that names the
# function. The forms that surely fit stand beside it.

load_helpers("NewServerUse")

const COUNT_METHODS = """
    function count_all(rest::Tuple{Vararg{Int}})::Int
        return length(rest)
    end

    function count_all(rest::Tuple{String,Vararg{Any}})::Int
        return 10 * length(rest)
    end

    function count_all(rest::Tuple{Symbol,Int})::Int
        return 100 * length(rest)
    end

    function count_all(rest)::Int
        return -1
    end

    """
const INVOKES = [
    ("Tuple{Vararg{Int}}", "(value, 2)", 2), ("Tuple{Int,Vararg{Int}}", "(value, 2)", 2), ("Tuple{Int,Vararg{Int}}", "(value,)", 1), ("Tuple{Vararg{Int}}", "(1, value)", 2), ("Tuple{Int,Int}", "(value, 2)", 2),
    # these forms work
    ("Tuple{Vararg{Int}}", "(1, 2)", 2), ("Tuple{String,Vararg{Int}}", "(\"a\", value)", 20), ("Tuple{Symbol,Int}", "(:a, value)", 200)]

@testset "an `invoke` with $type for $value" for (type, value, count) in INVOKES
    program = COUNT_METHODS * "function ask(value)::Int\n    return invoke(count_all, Tuple{$type}, $value)\nend\n\nfunction test_a()::Bool\n    return ask(1) == $count\nend\n"
    space = Module()
    include_string(space, program)
    @test Base.invokelatest(getglobal(space, :test_a))
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main", "--all"; input = program)
            @test !contains(answer, "a fault in the server")
            @test contains(answer, "\"passed\": 1") || contains(answer, "\"slot\": \"ask")
        end
    end
end
