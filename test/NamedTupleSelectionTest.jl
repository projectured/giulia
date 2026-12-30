# A method with a type parameter in the type of a tuple with names, as `f(y::Int, x::@NamedTuple{a::Any, b::T}) where {T}`. The parts of a tuple with names have exactly the written types,
# so the method does not take `(a = 1, b = 2)`. Each call is compared with stock Julia, once with a known type of the first argument and once with a type that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "TypeParameterComparison")

using Random: Xoshiro

const TUPLE_VALUES = """
    function hide(value)::Any
        return value
    end
    function open_first(first::Int)::@NamedTuple{a::Any, b::Int}
        return (a = first, b = 2)
    end
    function open_holder(box::Box{Int})::@NamedTuple{a::Holder{Int}}
        return (a = box,)
    end
    function open_real(first::Int)::@NamedTuple{a::Real, b::Int}
        return (a = first, b = 2)
    end
    function find_real(count::Int)::Union{Nothing,@NamedTuple{a::Real, b::String}}
        if count > 0
            return (a = count, b = "x")
        end
        return nothing
    end
    function open_union(value::Int)::@NamedTuple{a::Union{Nothing,Int}}
        return (a = value,)
    end
    """
const HOLDER = "@NamedTuple{a::Holder{T}}"

# The type of the argument, the type parameters, and the values. A value of `open_holder` has the type `@NamedTuple{a::Holder{Int}}`.
const FORMS = [
    (HOLDER, "T", ["(a = Box(1),)", "open_holder(Box(1))", "(b = Box(1),)", "(a = 1,)"]),
    ("@NamedTuple{a::Any, b::T}", "T", ["(a = 1, b = 2)", "open_first(1)", "(b = 2, a = 1)"]),
    ("@NamedTuple{a::Real, b::T}", "T", ["(a = 1, b = 2)", "open_real(1)", "open_first(1)"]),
    # No part of a written type changes, so these methods do not take a value with the type `Real` for `a`, also when `nothing` can stand in the place of the tuple.
    ("@NamedTuple{a::Union{Int,Nothing}, b::T}", "T", ["find_real(1)", "find_real(0)", "open_real(1)", "(a = 1, b = \"x\")"]),
    ("@NamedTuple{a::T, b::String}", "T<:Integer", ["find_real(1)", "find_real(0)", "(a = 1, b = \"x\")"]),
    ("@NamedTuple{a::Holder, b::T}", "T", ["(a = Box(1), b = 2)"]),
    ("@NamedTuple{a::Holder{Int}, b::T}", "T", ["(a = Box(1), b = 2)"]),
    ("@NamedTuple{a::T, b::T}", "T", ["(a = 1, b = 2)", "(a = 1, b = \"x\")"]),
    ("@NamedTuple{a::T, b::Vector{T}}", "T", ["(a = 1, b = [2])", "(a = 1, b = [\"x\"])"]),
    ("@NamedTuple{a::Union{Nothing,T}}", "T", ["(a = 1,)", "open_union(1)"]),
    ("@NamedTuple{a::Union{Int,T}}", "T", ["(a = 1,)", "(a = \"x\",)"]),
    ("@NamedTuple{a::Vector{T}}", "T", ["(a = [1],)", "(a = 1,)"]),
    ("@NamedTuple{a::T}", "T<:Holder", ["(a = Box(1),)", "open_holder(Box(1))", "(a = 1,)"]),
    ("@NamedTuple{a::T}", "T<:Real", ["(a = 1,)", "(a = \"x\",)"]),
    ("S", "T, S<:$HOLDER", ["(a = Box(1),)", "open_holder(Box(1))"]),
    ("@NamedTuple{a::Tuple{Holder{T}}}", "T", ["(a = (Box(1),),)"]),
    ("@NamedTuple{a::@NamedTuple{b::Holder{T}}}", "T", ["(a = (b = Box(1),),)"]),
    ("Tuple{$HOLDER,Int}", "T", ["((a = Box(1),), 1)", "(open_holder(Box(1)), 1)"]),
    ("Union{Nothing,$HOLDER}", "T", ["(a = Box(1),)", "open_holder(Box(1))"]),
    ("Union{Label,$HOLDER}", "T", ["(a = Box(1),)", "open_holder(Box(1))", "Label(1)"]),
    ("$HOLDER...", "T", ["(a = Box(1),)", "open_holder(Box(1))"]),
    ("Vector{$HOLDER}", "T", ["[(a = Box(1),)]", "[open_holder(Box(1))]"]),
    ("Vector{<:$HOLDER}", "T", ["[(a = Box(1),)]", "[open_holder(Box(1))]"]),
    ("Box{$HOLDER}", "T", ["Box((a = Box(1),))", "Box(open_holder(Box(1)))"]),
    ("Box{<:$HOLDER}", "T", ["Box((a = Box(1),))", "Box(open_holder(Box(1)))"]),
    # The parts of a tuple without names are only below the written types.
    ("Tuple{Holder{T},Int}", "T", ["(Box(1), 1)", "(1, 1)"]),
    ("Tuple{Union{Int,Nothing},T}", "T", ["(1, \"x\")", "(nothing, 1)", "(1.5, 1)"]),
    ("Tuple{Tuple{Holder{T}},Int}", "T", ["((Box(1),), 1)"]),
    ("Vector{Tuple{Holder{T}}}", "T", ["[(Box(1),)]"]),
]

@testset "the parts of a tuple with names have exactly the types of the method" begin
    definitions, calls = TYPE_DEFINITIONS * TUPLE_VALUES, String[]
    for (number, (type, parameters, values)) in enumerate(FORMS)
        definitions *= "function find_$number(y::Int, x::$type) where {$parameters}\n return \"own\"\nend\nfunction find_$number(y, x)\n return \"each\"\nend\n"
        append!(calls, ["find_$number(1, $value)" for value in values])
        append!(calls, ["find_$number($first, $value)" for first in ("hide(1)", "hide(\"x\")") for value in values])
    end
    @test find_call_differences(definitions, calls) == []
end

@testset "random methods with a tuple with names select as in stock Julia" begin
    differences, counts = compare_tuple_selections(Xoshiro(1), 60)
    @test differences == []
    @test counts["a call"] - counts["refused"] > 300
end
