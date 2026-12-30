# Fault 94. A call gives a value of an open type to a keyword whose type is a struct with type parameters, without its braces: `f(1; k = open_value(Box(1)))` for `f(a::Int; k::Box)`.
# The edit gives no error, but each test that reaches the call is blocked: "test_call() can not run, because f(Int) has an error". No answer says what the error is. The
# same call works with `k::Any`, with `k::Box{Any}` and with a value of a known type. Julia accepts each program, and language.md says that such a value gets a test when
# the program runs. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/KeywordOfOpenType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a keyword of the type $type takes a value of an open type" for (type, value) in
    (("Box", "Box(1)"), ("Two", "Two(1, 2)"), ("Vector", "[1]"), ("Ref", "Ref(1)"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                struct Box{T}
                    item::T
                end

                struct Two{A,B}
                    first::A
                    second::B
                end

                function open_value(x)::Any
                    return x
                end

                function f(a::Int; k::$type)
                    return a + 1
                end

                function test_call()
                    return f(1; k = open_value($value)) == 2
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
        end
    end
end
