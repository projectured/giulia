# Fault 375, found on `choose-by-tuple-parts` f5a081f00, and the same on main 216c65c21 and on 48fb584ef. `invoke(count_all, Tuple{Tuple{Vararg{Int}}}, (value, 2))` ends the edit with "a fault in the server: the index 0 is outside, the
# number of elements is 664" when `value` has an open type. The message names no line and no function, and the edit is lost.
#
# - The method that `invoke` runs has a tuple type with a `Vararg`, the value is a tuple literal, and only the run knows whether it fits this type. The written type can be `Tuple{Int,Int}` too. These work: a method with the type
#   `Tuple{Int,Int}`, a tuple literal that surely fits, and a value of an open type that is the whole tuple.
# - Other places with the same value and type have no fault: a call, a keyword, `isa` and `(value, 2)::Tuple{Vararg{Int}}` run, and a variable, a field and a result refuse the value with a message that names the types.
#
# The test takes the value of Julia, or an error of the edit that names the function. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/InvokeWithRestOfTuple.jl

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
