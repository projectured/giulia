# Fault 334, found on main 4390470ac. A variable has a type, as in `result::Own = value`, and a test calls the method. Then an edit adds a method of `Base.convert` for this type. The edit ends with "a fault in the server: the
# index 0 is outside, the number of elements is 712", and it is lost. The message names no line. A person comes to this edit in the usual way: the test stops with "no method changes a value of Int64 into Own", and
# the person writes this method.
#
# - The variable can also have the type `T` of a method with a type parameter, or `Union{Nothing,T}`. The new method can also take another type, such as `convert(::Type{Own}, text::String)`.
# - These work: all definitions in one text, no test or other method that calls the method, and a `convert` for another type.
#
# The fault depends on the order in which the server looks at the things, which `GIULIA_ORDER_SEED` gives. For one form, between 3 and 7 of 12 orders lose the edit. Without a seed, 47 of 48 edits were lost. So the
# test gives each form to servers with 12 orders, and a repair must be right for each of them.
#
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ConvertAfterTypedVariable.jl

load_helpers("NewServerUse")

const TYPED_VARIABLES = [
    ("result::Own", "function change(value)\n    result::Own = value\n    return result\nend\n", "change(3)"),
    ("result::T", "function change(::Type{T}, value) where {T}\n    result::T = value\n    return result\nend\n", "change(Own, 3)"),
    ("result::T with a value of a known type", "function change(::Type{T}, value::Int) where {T}\n    result::T = value\n    return result\nend\n", "change(Own, 3)"),
    ("result::Union{Nothing,T}", "function change(::Type{T}, value) where {T}\n    result::Union{Nothing,T} = value\n    return result\nend\n", "change(Own, 3)")]

@testset "a new `convert` for the type of a variable, $title" for (title, method, call) in TYPED_VARIABLES
    program = "struct Own\n    size::Int\nend\n\n$method\nfunction test_a()\n    return $call.size == 3\nend\n"
    own_convert = "function Base.convert(::Type{Own}, size::Int)::Own\n    return Own(size)\nend\n"
    space = Module()
    include_string(space, program * own_convert)
    @test Base.invokelatest(getglobal(space, :test_a))
    @testset "order $seed" for seed in 0:11
        mktempdir() do folder
            with_new_server(folder; order_seed = seed) do send
                send("branch", "together", "main")
                _, answer = send("set", "together", "--all"; input = program * "\n" * own_convert)
                @test contains(answer, "\"passed\": 1")
                @test first(send("set", "main"; input = program)) == 0
                code, answer = send("set", "main", "--all"; input = own_convert)
                @test (code, contains(answer, "a fault in the server")) == (0, false)
                @test contains(answer, "\"passed\": 1")
            end
        end
    end
end
