# A function has two methods with a type parameter, one with an argument of the type `Tuple` and one with another tuple type there. The edit is kept.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

make_methods(first, second) = """
    function count_parts(name::T, parts::$first) where {T}
        return 1
    end

    function count_parts(name::T, parts::$second) where {T}
        return 2
    end
    """

@testset "two methods with a type parameter can have two tuple types" begin
    mktempdir() do folder
        with_new_server(folder) do send
            for (index, (first, second)) in enumerate([("Tuple", "Tuple{Int,Int}"), ("Tuple", "Tuple{Vararg{Int}}"), ("Tuple", "Int"), ("Tuple", "NamedTuple")])
                send("branch", "work$index", "main")
                code, answer = send("set", "work$index"; input = make_methods(first, second))
                @test !contains(answer, "a fault in the server")
                @test code == 0
                _, answer = send("show", "work$index")
                @test count("function count_parts", answer) == 2
            end
        end
    end
end
