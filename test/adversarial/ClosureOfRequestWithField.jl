# Fault 36. An instance keeps a closure of a request. When the closure reads a field that only the run finds, as `y -> y.size` or `y -> getfield(y, :size)`, no later request can call it:
#
#   giulia evaluate worker 'read = y -> y.size'
#   giulia evaluate worker 'read(label)'
#   {"errors": [{"line": 1, "message": "the request calls closure 1 of a request, which can not run"}]}
#
# The same call in the request of the closure gives the value, and so do the closures `y -> hasfield(typeof(y), :size)`, `y -> string(y)` and `y -> y + 1` in a later request.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ClosureOfRequestWithField.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a later request can call a closure that reads a field of an open value" begin
    program = """
        struct Label
            size::Int
        end
        struct Icon
            size::Int
        end
        function make_label()::Any
            return Label(3)
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            @test first(send("set", "main"; input = program)) == 0
            @test first(send("start", "main", "worker")) == 0
            @test first(send("evaluate", "worker", "label = make_label()")) == 0
            for (body, value) in ("string(y)" => "\\\"Label(3)\\\"", "hasfield(typeof(y), :size)" => "true", "y.size" => "3", "getfield(y, :size)" => "3")
                @testset "y -> $body" begin
                    @test contains(send("evaluate", "worker", "read = y -> $body\nread(label)")[2], "\"value\": \"$value\"")
                    @test contains(send("evaluate", "worker", "read(label)")[2], "\"value\": \"$value\"")
                end
            end
            send("stop", "worker")
        end
    end
end
