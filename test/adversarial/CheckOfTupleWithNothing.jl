# Fault 379, found on `choose-by-tuple-parts` 40ee4a449, and the same on main 5e06518f8 and on 48fb584ef. `range isa Tuple{Int,Int}` ends the edit with "a fault in the server: the index 0 is outside, the number of
# elements is 663" when `range` is `(1, length(text))` on one path and `(nothing, nothing)` on the other. The message names no line and no function, and the edit is lost.
#
# - One part of the value must be a union of `Nothing` and one other type: `(2, 1)` beside `(3, nothing)` is enough, also with one part, with three parts and with names. The type after `isa` can be `Tuple{Int,Int}`,
#   `Tuple{Real,Real}`, `Tuple{Nothing,Nothing}` or `Tuple{Vararg{Int}}`.
# - A written type of the variable or of the result helps only when it is a union of two exact tuple types, as in `find_range(text::String)::Union{Tuple{Int,Int},Tuple{Nothing,Nothing}}`, or when the result is `Any`. These also
#   work: `range[1] !== nothing`, `range[1] isa Int && range[2] isa Int`, and `range == (1, 2)`.
# - On main, a method `is_range(range::Tuple{Int,Int})` for this value is refused, and the message says "test value 1 with `isa Tuple{Int,Int}` first", which is the form with the fault.
#
# - The same fault: `range::Tuple{Int,Int}` in a `try`, `invoke(add_parts, Tuple{Tuple{Int,Int}}, range)`, and `range isa Union{String,Tuple{Int,Int}}`.
#
# The test takes the value of Julia. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/CheckOfTupleWithNothing.jl

load_helpers("NewServerUse")

const CHECKS = [
    ("(nothing, nothing)", "(1, 2)", "Tuple{Int,Int}"), ("(3, nothing)", "(1, 2)", "Tuple{Int,Int}"), ("(nothing,)", "(1,)", "Tuple{Int}"), ("(nothing, nothing)", "(1, 2)", "Tuple{Vararg{Int}}"),
    ("(nothing, 2)", "(\"a\", 2)", "Tuple{String,Int}"), ("(first = nothing, last = nothing)", "(first = 1, last = 2)", "@NamedTuple{first::Int,last::Int}"),
    # this form works
    ("(\"a\", \"b\")", "(1, 2)", "Tuple{Int,Int}")]

@testset "`range isa $type` for $other and $value" for (other, value, type) in CHECKS
    program = """
        function find_range(text::String)
            if text == ""
                return $other
            end
            return $value
        end

        function has_range(text::String)::Bool
            range = find_range(text)
            return range isa $type
        end

        function test_a()::Bool
            return has_range("abc") && !has_range("")
        end
        """
    space = Module()
    include_string(space, program)
    @test Base.invokelatest(getglobal(space, :test_a))
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main", "--all"; input = program)
            @test !contains(answer, "a fault in the server")
            @test contains(answer, "\"passed\": 1")
        end
    end
end
