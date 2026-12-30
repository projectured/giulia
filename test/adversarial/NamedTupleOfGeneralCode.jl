# A general code makes a tuple with names whose part has the type `Tuple{Item,T}`. `===`, `isa` and the text of the value are those of stock Julia, or the message
# says that the language does not have the type yet (fault 73). A value that forgets the type of its part is wrong.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a general code makes a tuple with names whose part has the type of an open tuple, and asks for $name" for (name, argument, part, value, question) in (
        ("the same value", "x::T", "Tuple{Item,T}", "x", "held[1] === (a = (Small(2), value), b = 1)"),
        ("another type", "x::T", "Tuple{Item,T}", "x", "open_it(held[1]) isa @NamedTuple{a::Tuple{Small,T}, b::Int}"),
        ("the text", "x::T", "Tuple{Item,T}", "x", "string(held[1]) == \"(a = (Small(2), 1), b = 1)\""),
        ("the same value, when only the run knows that `T` is open", "x::Vector{T}", "Tuple{Small,T}", "x[1]", "held[1] === (a = (Small(2), value), b = 1)"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = """
                abstract type Item end

                struct Small <: Item
                    size::Int
                end

                function open_it(x)::Any
                    return x
                end

                function hold($argument) where {T}
                    value = $value
                    held = Vector{@NamedTuple{a::$part, b::Int}}(undef, 1)
                    held[1] = (a = (Small(2), value), b = 1)
                    return $question
                end

                function test_open()
                    return !hold(open_it($(argument == "x::T" ? "1" : "Any[1]")))
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            # The answer of stock Julia, or the message that the language does not have the type yet.
            @test contains(tests, "\"passed\": 1") || contains(answer * tests, "is not in the language yet")
        end
    end
end
