# Fault 377, found on `choose-by-tuple-parts` f5a081f00, and the same on main 216c65c21 and on 48fb584ef. The edit refuses a method of an operator, of `getindex` or of `setproperty!` with an argument `::Type{Int}`: "the type
# Type{Int} is not in the language yet". This is a known limit. But a call with an exact type, such as `registry[Int]`, then runs a more general method without a word, and Julia runs the refused one. A test of it ends with "failed",
# or it passes with the wrong value.
#
# - Only `DataType` as the type of the more general method shows it, because `DataType` is the exact type of `Int`. With `Type`, `Any`, `Type{<:Integer}` or a union in its place, the call is blocked because of the error, which
#   is right. The test has `Type` too.
# - A call with a value of an open type is blocked, and a function of the program, such as `pick(type::Type{Int})`, runs the right method.
#
# A call that can fit a method with an error must be blocked. When the language takes the method, the call must give the value of Julia. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ExactCallBesideRefusedMethod.jl

load_helpers("NewServerUse")

const REGISTRY = "struct Registry\n    size::Int\nend\n\nmutable struct Board\n    text::String\nend\n\n"
make_methods(general, head, body; result = "::String") = join(["function $(replace(head, "TYPE" => type))$result\n    $(replace(body, "VALUE" => repr(value)))\nend\n\n" for (type, value) in (general => "each type", "Type{Int}" => "whole numbers")])
const REFUSED_METHODS = [
    ("an index", "Base.getindex(registry::Registry, type::TYPE)", "return VALUE", "::String", "return Registry(1)[Int]"),
    ("an operator", "Base.:+(registry::Registry, type::TYPE)", "return VALUE", "::String", "return Registry(1) + Int"),
    ("a property", "Base.setproperty!(board::Board, name::Symbol, type::TYPE)", "setfield!(board, :text, VALUE)\n    return nothing", "", "board = Board(\"\")\n    board.type = Int\n    return board.text"),
    ("a function of the program", "pick(type::TYPE)", "return VALUE", "::String", "return pick(Int)")]

@testset "an exact call never runs another method in place of a refused one, $title beside `$general`" for (title, head, statements, result, body) in REFUSED_METHODS, general in ("DataType", "Type")
    program = REGISTRY * make_methods(general, head, statements; result) * "function read_text()::String\n    $body\nend\n"
    space = Module()
    include_string(space, program)
    @test Base.invokelatest(getglobal(space, :read_text)) == "whole numbers"
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main", "--all"; input = program * "\nfunction test_right()\n    return read_text() == \"whole numbers\"\nend\n\nfunction test_other()\n    return read_text() == \"each type\"\nend\n")
            is_refused = contains(answer, "is not in the language yet")
            _, answer = send("test", "main", "--all")
            if is_refused
                @test contains(answer, "\"passed\": 0") && !contains(answer, "\"outcome\"")
            else
                @test contains(answer, "\"passed\": 1") && contains(answer, "test_other") && !contains(answer, "test_right")
            end
        end
    end
end
