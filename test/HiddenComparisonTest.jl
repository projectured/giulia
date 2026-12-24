# The comparisons that no text of a program shows: `!=` calls `==`, `a > b` calls `b < a`, `<` calls `isless`, and the comparison of two arrays or of two tuples calls `==` for their
# parts. A method of the program with type parameters must win there for the values of an open type too.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

using Random: Xoshiro, shuffle

# An own comparison with a type parameter beside the comparisons of the language. `!=`, the order `<`, and the parts of arrays, tuples and structs call it, and no text of the program shows
# such a call. `Own` has methods for each `T`, `Half` has them for some of the types, and `Plain` has none.
const OWN_COMPARISONS = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Own{T}
        value::T
        note::Int
    end
    struct Half{T}
        value::T
        note::Int
    end
    struct Plain{T}
        value::T
    end
    mutable struct Moving{T}
        value::T
    end
    function hide(value)::Any
        return value
    end
    function Base.:(==)(a::Own{T}, b::Own{T}) where {T}
        return a.note == b.note
    end
    function Base.isless(a::Own{T}, b::Own{T}) where {T}
        return a.note < b.note
    end
    function Base.:(==)(a::Half{T}, b::Half{S}) where {T<:Integer,S<:Real}
        return a.note == b.note
    end
    function Base.isless(a::Half{T}, b::Half{S}) where {T<:Integer,S<:Real}
        return a.note < b.note
    end
    function Base.:(==)(a::Moving{T}, b::T) where {T}
        return true
    end
    function compare_equal(a, b)
        return string(a == b, a != b)
    end
    function compare_order(a, b)
        return string(a < b, a > b)
    end
    function compare_less(a, b)
        return string(isless(a, b))
    end
    function compare_arrays(a, b)
        return string(Any[a] == Any[b], Any[a, 1] != Any[b, 1])
    end
    function compare_tuples(a, b)
        return string((a, 1) == (b, 1), (a, 1) != (b, 1), (1, a) == (1, b))
    end
    function compare_inside(a::T, b::S) where {T,S}
        return string(a == b, a != b, [a] == [b], [a] != [b])
    end
    function compare_boxes(a, b)
        return string(Plain(a) == Plain(b), Plain(a) != Plain(b))
    end
    function find_smallest(a, b)
        if isless(b, a)
            return string("the second", b == a)
        end
        return string("the first", b == a)
    end
    """
const COMPARED_VALUES = ["Own(1, 1)", "Own(2, 1)", "Own(1, 2)", "Own(\"a\", 1)", "Own{Any}(1, 1)", "Half(1, 1)", "Half(2, 1)", "Half(1.5, 1)", "Half(\"a\", 1)", "Half(true, 2)", "Plain(1)", "Moving(1)",
                         "1", "\"a\"", "nothing", "Label(1)", "[1]", "Own[Own(1, 1)]", "[Own(1, 1)]", "[Own(2, 1)]"]
const COMPARED_PAIRS = [(value, other) for value in COMPARED_VALUES for other in COMPARED_VALUES]
const COMPARISON_CALLS = ["$name(hide($value), hide($other))"
                          for (index, name) in enumerate(("compare_equal", "compare_order", "compare_less", "compare_arrays", "compare_tuples", "compare_inside", "compare_boxes", "find_smallest"))
                          for (value, other) in [collect(zip(COMPARED_VALUES, COMPARED_VALUES)); shuffle(Xoshiro(index), COMPARED_PAIRS)[1:40]]]

@testset "an own comparison with a type parameter wins where the language calls it" begin
    # The language compares no two arrays and no two texts with `<` when only the run knows them. All 3,200 calls of these pairs had no other difference.
    differences = find_call_differences(OWN_COMPARISONS, COMPARISON_CALLS)
    @test filter(((_, text),) -> !contains(text, r"^Giulia has no `(<|isless)` of `(String|Vector.*)` and `(String|Vector.*)` yet"), differences) == []
    @test length(differences) < 30
end
