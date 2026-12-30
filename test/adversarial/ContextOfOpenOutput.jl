# Fault 124. `IOContext(io, :compact => true)` in a method whose `io` has no type, or a union with `IO`. The command that brings the method ends with "a fault in the server: the
# print of the language has no function %add_key(Any, Symbol, Bool)", and the edit is lost. Stock Julia takes the method. With `io::IO` the edit is right, and with `io::Int` the
# answer has a clear error. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ContextOfOpenOutput.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an IOContext of a value whose type only the run knows" begin
    calls = ["io" => "IOContext(io, :compact => true)", "io" => "IOContext(io)", "io::Union{IO,Nothing}" => "IOContext(io, :compact => true)", "io, other" => "IOContext(io, other)"]
    mktempdir() do folder
        with_new_server(folder) do send
            for (place, (arguments, call)) in enumerate(calls)
                @testset "$call with $arguments" begin
                    branch = "edit-$place"
                    send("branch", branch, "main")
                    _, answer = send("set", branch, "--all"; input = "function use($arguments)\n    return $call\nend\n")
                    # The edit is right, or it has an error with a line. Both keep the text of the method.
                    @test !contains(answer, "a fault in the server")
                    _, text = send("show", branch, "use")
                    @test contains(text, "IOContext")
                end
            end
        end
    end
end
