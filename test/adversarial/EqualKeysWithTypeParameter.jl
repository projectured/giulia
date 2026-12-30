# An own `==` with a type parameter, and `isequal` or `hash` with a value of an open type. Both ask for the `==` of the value. The selection of a method with a
# type parameter for an open value is not in the language yet, and `a == b` gives this message at its line. The two functions have no such message:
#
# - `isequal(a, b)` loses the edit with "a fault in the server: the index 1 is outside, the number of elements is 0". Each other error in an own `==` has the same
#   result, such as a field that does not exist,
# - `hash(a)` gives an accepted edit, and then no test of the branch runs: "a fault in the server: … the machine code has no function".
#
# The tests fail until the repair:
#
#   julia --project test/runtests.jl test/adversarial/EqualKeysWithTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const BOX_WITH_EQUALITY = """
    struct Box{T}
        value::T
    end

    function Base.:(==)(a::Box{T}, b::Box{T}) where {T}
        return a.value == b.value
    end
    """

@testset "isequal with an open value beside an own == with a type parameter keeps the edit" begin
    question = """

        function is_same_key(a, b)
            return isequal(a, b)
        end

        function test_numbers()
            return is_same_key(1, 1)
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("branch", "second", "main")
            # One edit with both parts.
            _, answer = send("set", "main"; input = BOX_WITH_EQUALITY * question)
            @test !contains(answer, "a fault in the server")
            _, answer = send("show", "main")
            @test contains(answer, "isequal(a, b)")
            # The equality comes with a second edit, after the program ran.
            send("set", "second"; input = question)
            _, answer = send("test", "second", "--all")
            @test contains(answer, "\"passed\": 1")
            _, answer = send("set", "second"; input = BOX_WITH_EQUALITY)
            @test !contains(answer, "a fault in the server")
            _, answer = send("show", "second")
            @test contains(answer, "struct Box{T}")
        end
    end
end

@testset "hash with an open value beside an own == with a type parameter stops no other test" begin
    question = """

        function get_hash(a)
            return hash(a)
        end

        function test_hash()
            return get_hash(1) == get_hash(1.0)
        end

        function test_sum()
            return 1 + 1 == 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = BOX_WITH_EQUALITY * question)
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "a fault in the server")
            # `test_sum` has no hash. `test_hash` can be blocked by a message at `hash(a)`.
            @test contains(answer, "\"passed\": 1") || contains(answer, "\"passed\": 2")
        end
    end
end

@testset "isequal with an open value beside an own == with an error keeps the edit" begin
    program = """
        struct Name
            text::String
        end

        function Base.:(==)(a::Name, b::Name)
            return a.txt == b.text
        end

        function is_same_key(a, b)
            return isequal(a, b)
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main"; input = program)
            @test !contains(answer, "a fault in the server")
            # The message names the field, and the program has the edit.
            @test contains(answer, "Name has no field txt")
            _, answer = send("show", "main")
            @test contains(answer, "a.txt == b.text")
        end
    end
end

@testset "after an isequal with an open value left the program, an own == with an error keeps the edit" begin
    # The branch keeps the check of `isequal(Any, Any)`, so the fault comes back in a program without an `isequal`.
    with_key = """
        function is_same(a, b)
            return isequal(a, b)
        end
        """
    without_key = """
        function is_same(a, b)
            return true
        end
        """
    equality = """
        function Base.:(==)(a::Missing, b::Missing)
            return true
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = with_key)
            send("set", "main"; input = without_key)
            _, answer = send("set", "main"; input = equality)
            @test !contains(answer, "a fault in the server")
            @test contains(answer, "there is no type Missing")
        end
    end
end
