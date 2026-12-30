# The default value of a keyword has a wrong type for the exact code of one call: `x` is a `Box`, and the keyword needs an `Int`. The edit gives an error, or the
# test stops with a message. A blocked test without a message is a fault (fault 56).

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a wrong default value of a keyword gives an error or a stop for the exact code of a call, with $name" for (name, signature, call) in
    (("one keyword", "scale(x::T; factor::Int = x)", "scale(Box(1))"), ("a keyword of the call", "scale(x::T; name::Int = 1, factor::Int = x)", "scale(Box(1); name = 2)"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                struct Box
                    size::Int
                end

                function $signature where {T}
                    return 1
                end

                function test_scale()
                    $call
                    return true
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test contains(answer, "the keyword factor needs Int, x gives Box") || contains(tests, "\"outcome\": \"stopped\"")
        end
    end
end

# A `Vector{Int}` in a variable of the type `Vector{String}` would make the run read its numbers as texts.
@testset "a wrong default value of a keyword never gets into a variable of another type, with $name" for (name, signature, body, call) in
    (("an array of texts", "scale(x::T; y::Vector{T} = [1])", "ncodeunits(y[1])", "scale(\"a\") == 1"), ("the text of an array", "scale(x::T; y::Vector{T} = [1])", "string(y)", "scale(\"a\") == \"[1]\""),
     ("another keyword in the call", "scale(x::T; k::Int = 1, y::Vector{T} = [1])", "ncodeunits(y[1])", "scale(\"a\"; k = 2) == 1"),
     ("a value of the type parameter", "scale(x::T; y::T = 1)", "y", "scale(\"a\") == 1"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                function $signature where {T}
                    return $body
                end

                function test_scale()
                    return $call
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test !contains(tests, "\"outcome\": \"crashed\"") && !contains(tests, "a fault in the server")
            @test contains(answer, "the keyword y needs") || contains(tests, "\"outcome\": \"stopped\"")
        end
    end
end
