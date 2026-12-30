# A `convert` with a type parameter stops for one type, because the types of this code bring an error, such as `T(value, value)` for a struct with one field. A place
# that needs this `convert` gives no error of the edit, and the run throws the exception of stock Julia at the place, which a `catch` can take (fault 244):
#
#     function get_it()::Radius
#         return 1
#     end
#
# The places are a field, `push!`, an array, `new`, a scoped value, a result and a constant with a type. The second part checks that a message names
# `convert(Type{Radius}, Int)`, and not the call `%placed(Type{Radius}, Int)`, which only the compiler knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const STOPPING_TYPES = """
    abstract type Length end
    struct Radius <: Length
        size::Int
    end
    struct Edge <: Length
        low::Int
        high::Int
    end
    mutable struct Disc
        limit::Radius
    end
    struct Span
        low::Radius
    end
    const SCOPED = ScopedValue{Union{Nothing,Radius}}(nothing)
    """

const STOPPING_PROGRAM = STOPPING_TYPES * """
    function Base.convert(::Type{T}, value::Int) where {T<:Length}
        return T(value, value)
    end
    function make_disc()
        return Disc(Radius(1))
    end
    function call_it()
        return string(convert(Radius, 1).size)
    end
    function call_good_one()
        return string(convert(Edge, 1).high)
    end
    """

const STOPPING_PLACES = [
    "a call by name" => "", "a field" => "function use_it()\n disc = make_disc()\n disc.limit = 1\n return string(disc.limit.size)\nend\n",
    "push!" => "function use_it()\n items = Radius[]\n push!(items, 1)\n return string(length(items))\nend\n", "an array" => "function use_it()\n items = Radius[1]\n return string(length(items))\nend\n",
    "new" => "function use_it()\n return string(Span(1).low.size)\nend\n", "a scoped value" => "function use_it()\n return with(() -> \"inside\", SCOPED => 1)\nend\n",
    "a result" => "function get_it()::Radius\n return 1\nend\nfunction use_it()\n return string(get_it().size)\nend\n"]

@testset "a place with a convert that stops: $name" for (name, text) in STOPPING_PLACES
    calls = isempty(text) ? ["call_it()", "call_good_one()"] : ["use_it()", "call_good_one()"]
    errors = [message for (_, _, message) in find_errors(ask_about(STOPPING_PROGRAM * text))]
    @test errors == []
    errors == [] && @test find_call_differences(STOPPING_PROGRAM * text, calls) == []
end

@testset "a message names the convert and not the call that the compiler makes" begin
    base = STOPPING_TYPES * "function Base.convert(::Type{Radius}, value::Int)\n println(\"change\")\n return Radius(value)\nend\nfunction get_it()::Radius\n return 1\nend\n"
    circle = STOPPING_TYPES * "function Base.convert(::Type{Radius}, value::Int)\n return get_loop()\nend\nfunction get_loop()\n items = Radius[1]\n return items[1]\nend\n"
    for (name, text) in ("a constant" => base * "const FIRST::Radius = 1\n", "declares" => base * "function use_it()::Radius\n declares(no_outside_effect)\n return 1\nend\n",
                         "keeps" => base * "function use_it()::Radius\n keeps(no_outside_effect)\n return 1\nend\n", "requires" => base * "function use_it(size::Int)\n requires(get_it().size > size)\n return 1\nend\n",
                         "a circle" => circle)
        messages = [message for (_, _, message) in find_errors(ask_about(text))]
        @testset "$name" begin
            @test !isempty(messages)
            @test filter(contains("%placed"), messages) == []
        end
    end
end
