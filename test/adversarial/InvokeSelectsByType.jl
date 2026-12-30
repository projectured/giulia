# The types in the braces of `invoke` and `hasmethod` select, and not the values (faults 145 and 146):
#
# - `invoke(f, Tuple{Val, Int}, Val(:dark), 1)` calls the method for `::Val`, also when `f` has one for `::Val{:dark}`. If it has only the special one, the call
#   throws a `MethodError`. With `typeof(x)` in the braces and a type in `x`, a method for `::DataType` or `::Type` wins against one for `::Type{Int}`;
# - `hasmethod(f, Tuple{typeof(x)})` with the value `Int` in `x` is `true` when `f` has a method for `::Type{T} where {T}` and one for `::Type{Int}`.
#
# For `invoke`, the test also takes an error of the edit that says that the form is not in the language yet. A wrong value fails.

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
