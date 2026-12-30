# Faults 145 and 146, on the branch type-families (merged commit e1dea4f9b). The types in the braces must select, and not the values (decision 145 of architecture-decisions.md):
#
# - 145: `invoke(f, Tuple{Val, Int}, Val(:dark), 1)` calls the method for `::Val{:dark}`, and Julia calls the method for `::Val`. A special method that calls the general one in this way calls
#   itself. If `f` has only the special method, Julia throws a `MethodError`, and Giulia calls it. The same comes for a type as the value, with `typeof(x)` in the braces: a method for
#   `::Type{Int}` wins, and Julia takes the method for `::DataType` or `::Type`.
# - 146: `hasmethod(f, Tuple{typeof(x)})` with the value `Int` in `x` gives `false` when `f` has a method for `::Type{T} where {T}` and one for `::Type{Int}`. Julia gives `true`.
#
# The test takes the result of Julia. For 145, it also takes an error of the edit that says that the form is not in the language yet, as commit af1533cde gives it. A wrong value fails:
#
#   julia --project test/runtests.jl test/adversarial/InvokeSelectsByType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the types in the braces select, and not the values" begin
    program = """
        function get_open(value)::Any
            return value
        end

        function get_color(theme::Val, size::Int)::String
            return "each"
        end

        function get_color(theme::Val{:dark}, size::Int)::String
            return "dark"
        end

        function get_line(theme::Val)::String
            return "each"
        end

        function get_line(theme::Val{:dark})::String
            return string("dark ", invoke(get_line, Tuple{Val}, theme))
        end

        function get_dark(theme::Val{:dark}, size::Int)::String
            return "dark"
        end

        function get_text(type::DataType, size::Int)::String
            return "data"
        end

        function get_text(type::Type{Int}, size::Int)::String
            return "Int"
        end

        function get_name(type::Type{T})::String where {T}
            return "each"
        end

        function get_name(type::Type{Int})::String
            return "Int"
        end

        function get_text_of_kind(type, size)
            return invoke(get_text, Tuple{typeof(type), typeof(size)}, type, size)
        end

        function has_name(type)
            return hasmethod(get_name, Tuple{typeof(type)})
        end

        function test_value()
            return invoke(get_color, Tuple{Val, Int}, Val(:dark), 1) == "each"
        end

        function test_special_calls_general()
            return get_line(Val(:dark)) == "dark each"
        end

        function test_no_method()
            try
                invoke(get_dark, Tuple{Val, Int}, Val(:dark), 1)
            catch e
                return e isa MethodError
            end
            return false
        end

        function test_type()
            return get_text_of_kind(get_open(Int), get_open(1)) == "data"
        end

        function test_question()
            return has_name(get_open(Int))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0
            for message in eachmatch(r"\"message\": \"([^\"]*)", answer)
                @test contains(message[1], "is not in the language yet")
            end
            _, answer = send("test", "main", "--all")
            for name in ("test_value()", "test_special_calls_general()", "test_no_method()", "test_type()")
                @testset "$name" begin
                    @test !contains(answer, "{\"test\": \"$name\", \"outcome\"")
                end
            end
            @testset "test_question()" begin
                @test !contains(answer, "{\"test\": \"test_question()\"")
            end
        end
    end
end
