# Fault 128, on the head 5e88faf75 of the open properties. A struct hands each name that it does not have on to another struct. `giulia uses` then lists `barrier.size` under
# `open_uses` of `Label.size`. It does so when the own method has the form `getproperty(barrier::Wrap, name::Symbol)`. With the form `getproperty(barrier::T, name::Symbol) where {T<:Wrap}`,
# which means the same, each use with a known object is not in the answer. The answer to `rename` has no word about a method with type parameters that uses the name.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/UsesOfHandedName.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "uses of a field whose name another struct hands on" begin
    start = """
        struct Label
            size::Int
        end

        abstract type Wrap end

        struct Barrier <: Wrap
            inner::Label
        end

        function get_size(barrier::Barrier)
            return barrier.size
        end

        function get_exact_size(barrier::T)::Any where {T}
            return barrier.size
        end

        function test_size()
            return get_size(Barrier(Label(5))) == 5 && get_exact_size(Barrier(Label(5))) == 5
        end

        """
    body = "\n    if hasfield(typeof(barrier), name)\n        return getfield(barrier, name)\n    end\n    return getproperty(getfield(barrier, :inner), name)\nend\n"
    heads = ["an abstract type" => "function Base.getproperty(barrier::Wrap, name::Symbol)::Any",
             "a type parameter" => "function Base.getproperty(barrier::T, name::Symbol)::Any where {T<:Wrap}"]
    mktempdir() do folder
        with_new_server(folder) do send
            for (place, (name, head)) in enumerate(heads)
                @testset "$name" begin
                    branch = "edit-$place"
                    send("branch", branch, "main")
                    code, _ = send("set", branch, "--all"; input = start * head * body)
                    @test code == 0
                    _, answer = send("test", branch, "--all")
                    @test contains(answer, "\"passed\": 1")
                    _, answer = send("uses", branch, "Label.size")
                    @test contains(answer, "get_size(Barrier)")
                    @test contains(answer, "get_exact_size(Any)")
                end
            end
        end
    end
end
