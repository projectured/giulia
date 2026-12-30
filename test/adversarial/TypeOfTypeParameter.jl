# Fault 139, on the branch type-families (956b0d396). In the code for a value whose type only the run knows, a type parameter `T` that stands for `Type` counts as a `DataType`:
# `T isa DataType` gives `true`, and a method for `::DataType` takes it. In Julia, `Type` is a `UnionAll`. At other places, the run ends with "the type Type as a value is not in the
# language yet", which no `catch` takes. The test takes the result of Julia, and also this end. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/TypeOfTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a type parameter that stands for Type is no DataType" begin
    program = """
        struct Tag{T}
            number::Int
        end

        function get_open(value)::Any
            return value
        end

        function is_data_type(tag::Tag{T}) where {T}
            return T isa DataType
        end

        function is_abstract(tag::Tag{T}) where {T}
            return isabstracttype(T)
        end

        function test_data_type()
            return !is_data_type(get_open(Tag{Type}(1)))
        end

        function test_abstract()
            return is_abstract(get_open(Tag{Type}(1)))
        end

        function test_other_types()
            return is_data_type(get_open(Tag{Int}(1))) && !is_data_type(get_open(Tag{Vector}(1))) && is_abstract(get_open(Tag{Any}(1)))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            for name in ("test_data_type()", "test_abstract()")
                @test !contains(answer, "{\"test\": \"$name\", \"outcome\": \"failed\"")
            end
            @test !contains(answer, "{\"test\": \"test_other_types()\"")
        end
    end
end
