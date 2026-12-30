# Fault 328, found on main 4390470ac and also on `wrong-answers` 8b7953d50. A call of a type in braces with a type parameter, such as `Crate{T}(items...)`, ends the edit with "a fault in the server: the
# index 1 is outside, the number of elements is 0", when the struct has a default constructor, the call has a list, and the value for the field `value::T` is not written with the type `T`, as in `Crate{T}(value, others...)` with `value::T`. No call and no test is needed. The edit
# is lost, and the message names no line. Stock Julia takes each program. `main` took them until aa74b6ffb (2026-12-29 11:13), and the merge 944808ff0 of `six-gaps` brought the fault. The struct with a field `Vector{T}` ended the edit already on f92e0af53 (2026-12-28). With an own constructor for a
# list, such as `Crate{T}(items...) where {T}`, the edit has a clear message about a limit of the language, and `Crate{Int}(items...)` works. The first program is the one of an older fault:
#
# Fault 149, on the branch named-tuple-forms (1337c2bc1). In a function with a type parameter `T`, a call such as `Crate{T}(value, others...)` names a type in braces with `T` and has a list.
# The language selects no constructor for it:
#
# - With a list of any number of values, the call throws a `MethodError` for a value whose type the compiler knows, and it ends the run with "there is no type T" for each other value.
# - With a list whose count the compiler knows, such as `(count,)...`, the run also ends with "there is no type T", or the edit gives this error.
#
# The same call without a list, `Crate{T}(value, count)`, gives the result of Julia. The test takes the result of Julia, and for the open value `get_open("a")` also a stop with a clear limit of the language. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ListCallOfTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a constructor with a type parameter in its braces takes a list" begin
    program = """
        struct Crate{T}
            value::T
            count::Int
        end

        function get_open(value)::Any
            return value
        end

        function make_plain(value::T, count) where {T}
            return Crate{T}(value, count)
        end

        function make_crate(value::T, others...) where {T}
            return Crate{T}(value, others...)
        end

        function make_of_tuple(value::T, others::Tuple{Int}) where {T}
            return Crate{T}(value, others...)
        end

        function make_of_type(::Type{T}, items...) where {T}
            return Crate{T}(items...)
        end

        function test_plain()
            return make_plain(1, 2).count == 2 && make_plain(get_open("a"), 2).count == 2
        end

        function test_known_type()
            return make_crate(1, 2).count == 2
        end

        function test_open_value()
            return make_crate(get_open("a"), 2).count == 2
        end

        function test_known_count()
            return make_of_tuple(1, (2,)).count == 2
        end

        function test_type()
            return make_of_type(Int, 1, 2).count == 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main", "--all"; input = program)
            @test code == 0
            _, answer = send("test", "main", "--all")
            for name in ("test_plain()", "test_known_type()", "test_open_value()", "test_known_count()", "test_type()")
                @testset "$name" begin
                    # A stop with a clear limit is no fault. Only the call with a value of an open type has one.
                    has_limit = name == "test_open_value()" && occursin(r"\{\"test\": \"test_open_value\(\)\", \"outcome\": \"stopped\", \"reason\": \"[^\"]*not in the language yet", answer)
                    @test has_limit || !contains(answer, "{\"test\": \"$name\"")
                end
            end
        end
    end
end

# Each struct with the method that calls it, and a call that gives 4 in stock Julia.
const LIST_CALLS = [
    ("a type as the first argument", "struct Crate{T}\n    value::T\n    count::Int\nend\n", "function make_it(::Type{T}, items...) where {T}\n    return Crate{T}(items...).count\nend\n", "make_it(Int, 3, 4)"),
    ("a value as the first argument", "struct Crate{T}\n    value::T\n    count::Int\nend\n", "function make_it(value::T, items...) where {T}\n    return Crate{T}(items...).count\nend\n", "make_it(1, 3, 4)"),
    ("a value before the list", "struct Crate{T}\n    value::T\n    count::Int\nend\n", "function make_it(::Type{T}, first, items...) where {T}\n    return Crate{T}(first, items...).count\nend\n", "make_it(Int, 3, 4)"),
    ("the type of a struct", "struct Crate{T}\n    value::T\n    count::Int\nend\n", "function make_it(crate::Crate{T}, items...) where {T}\n    return Crate{T}(items...).count\nend\n", "make_it(Crate(1, 2), 3, 4)"),
    ("a tuple with two values", "struct Crate{T}\n    value::T\n    count::Int\nend\n", "function make_it(value::T, items::Tuple{Int,Int}) where {T}\n    return Crate{T}(items...).count\nend\n", "make_it(1, (3, 4))"),
    ("two type parameters", "struct Couple{A,B}\n    first::A\n    count::B\nend\n", "function make_it(value::A, items...) where {A}\n    return Couple{A,Int}(items...).count\nend\n", "make_it(1, 3, 4)"),
    ("an own constructor for the types of the fields", "struct Crate{T}\n    value::T\n    count::Int\n    function Crate{T}(value::T, count::Int) where {T}\n        return new{T}(value, count)\n    end\nend\n",
     "function make_it(value::T, items...) where {T}\n    return Crate{T}(items...).count\nend\n", "make_it(1, 3, 4)"),
    ("a field with a list", "struct Page{T}\n    items::Vector{T}\n    count::Int\nend\n", "function make_it(::Type{T}, items...) where {T}\n    return Page{T}(items...).count\nend\n", "make_it(Int, [3], 4)"),
    ("a type without a type parameter", "struct Crate{T}\n    value::T\n    count::Int\nend\n", "function make_it(items...)\n    return Crate{Int}(items...).count\nend\n", "make_it(3, 4)")]

@testset "the edit takes a list for a type in braces: $title" for (title, struct_text, method, call) in LIST_CALLS
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = "$struct_text\n$method\nfunction test_call()\n    return $call == 4\nend\n")
            @test (code, contains(answer, "a fault in the server")) == (0, false)
            @test contains(answer, "\"passed\": 1")
        end
    end
end
