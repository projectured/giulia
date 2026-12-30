# An instance keeps a type as a value, as `kind = Small`, and no code of the program names this type as a value. Then a `collect` runs. After it, `kind === Small` is `false`, also
# with `kind == Small`, for an element of an array, and for `typeof(value) === kind`. The value of `kind` is the address of the description of the type. The `collect` deletes the
# description from the store, because no program needs it, although the instance holds it. So the code of the next request gets a new description at another address. An update with
# a changed program makes the values equal again. Without a `collect`, each question gives `true`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/TypeInInstanceAfterCollect.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a type that an instance holds is the same type after a collect" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                struct Small
                    size::Int
                end

                struct Box{T}
                    value::T
                end

                function open_it(value)::Any
                    return value
                end
                """)
            @test code == 0 && contains(answer, "\"errors\": []")
            @test first(send("start", "main", "worker")) == 0
            @test first(send("evaluate", "worker", "kind = open_it(Small); kinds = Any[Small, Box{Int}, Tuple{Int,Int}]; value = open_it(Small(1))")) == 0
            questions = ("kind === Small", "kind == Small", "kinds[2] === Box{Int}", "kinds[3] === Tuple{Int,Int}", "typeof(value) === Small", "typeof(value) === kind", "value isa Small")
            ask_all() = [question => contains(last(send("evaluate", "worker", question)), "\"value\": \"true\"") for question in questions]
            expected = [question => true for question in questions]
            @test ask_all() == expected
            @test first(send("collect")) == 0
            @test ask_all() == expected
        end
    end
end
