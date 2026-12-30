# Fault 155, found on e27a59c32 and also on 183211dd1. A test that does not pass calls a method with an argument without a name, such as `::Int` or `::Type{T}`. `explain` of this test ends with
# "a fault in the server: the index 0 is outside, the number of elements is …". For an argument with a name and the type `Type{T}`, `explain` prints the type as a list of empty parts,
# `[, , , , , , , ]`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ExplainUnnamedArgument.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "explain of a call with an argument without a name" begin
    methods = ["a number" => ("::Int, x::Int", "", "take(5, 1)"), "a type" => ("::Type{T}, x::Int", " where {T}", "take(Int, 1)"), "a type with a name" => ("type::Type{T}, x::Int", " where {T}", "take(Int, 1)"),
               "a name" => ("first::Int, x::Int", "", "take(5, 1)")]
    mktempdir() do folder
        with_new_server(folder) do send
            for (place, (name, (arguments, limits, call))) in enumerate(methods)
                @testset "$name" begin
                    branch = "edit-$place"
                    send("branch", branch, "main")
                    code, _ = send("set", branch, "--all"; input = "function take($arguments)::Int$limits\n    return x\nend\n\nfunction test_take()\n    return $call == 2\nend\n")
                    @test code == 0
                    code, answer = send("explain", branch, "test_take")
                    @test code == 0 && !contains(answer, "a fault in the server")
                    @test contains(answer, "\"outcome\": \"failed\"") && !contains(answer, "[, ")
                end
            end
        end
    end
end
