# Fault 84. An instance keeps a type as a value, and an edit gives this type another description, for example with a new abstract type above it. The instance
# takes the update, and then the kept type is not `===` to the type of now. Both name the same type and have the same `objectid`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/KeptTypeAfterUpdate.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const KEPT_TYPE_PROGRAM = """
    abstract type Item end

    abstract type Shape <: Item end

    struct Small <: Item
        size::Int
    end

    struct Pair{T} <: Item
        value::T
    end

    function plus(a::Int, b::Int)
        return a + b
    end
    """

"The requests that must give `true` before and after each update."
const KEPT_TYPE_REQUESTS = ["small_type === Small", "typeof(small) === small_type", "small_type == Small", "pair_type === Pair{Int}", "plus_type === typeof(plus)", "item_type === Item",
                            "objectid(small_type) == objectid(Small)"]

@testset "a type that an instance keeps is the same type after an update" begin
    edits = ["the struct is below another abstract type" => "struct Small <: Shape\n    size::Int\nend\n",
             "the struct with a type parameter is below another abstract type" => "struct Pair{T} <: Shape\n    value::T\nend\n",
             "the abstract type is below a new one" => "abstract type Top end\n\nabstract type Item <: Top end\n",
             "the struct gets its first call" => "function (small::Small)(factor::Int)\n    return small.size * factor\nend\n",
             "the function gets another method" => "function plus(a::Int, b::Int, c::Int)\n    return a + b + c\nend\n",
             "another function is new" => "function minus(a::Int, b::Int)\n    return a - b\nend\n"]
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = KEPT_TYPE_PROGRAM)
            @test code == 0
            for (number, (name, edit)) in enumerate(edits)
                @testset "$name" begin
                    branch = "edit-$number"
                    send("branch", branch, "main")
                    code, _ = send("start", branch, branch)
                    @test code == 0
                    for request in ("small = Small(1)", "small_type = Small", "pair_type = Pair{Int}", "plus_type = typeof(plus)", "item_type = Item")
                        code, _ = send("evaluate", branch, request)
                        @test code == 0
                    end
                    find_wrong_answers() = filter(request -> !contains(last(send("evaluate", branch, request)), "\"value\": \"true\""), KEPT_TYPE_REQUESTS)
                    @test find_wrong_answers() == []
                    code, answer = send("set", branch; input = edit)
                    @test (code, contains(answer, "\"errors\": []")) == (0, true)
                    code, _ = send("update", branch)
                    @test code == 0
                    @test find_wrong_answers() == []
                    send("stop", branch)
                end
            end
        end
    end
end
