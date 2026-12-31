# The call of a type that gives only the first of its type parameters, such as `type(values)` where a variable holds `Grid{Int}` of a `Grid{T,C}`: it has the results of the call by the name

load_helpers("CallComparison", "LibraryCalls", "TypeParameterComparison")
using Random: Xoshiro

const GRIDS = """
    function open_value(value)::Any
        return value
    end
    function make(type, values...)
        return type(values...)
    end
    function make(type, value)
        return type(value)
    end
    function make(type, first, second)
        return type(first, second)
    end
    function make_keyed(type, values...; options...)
        return type(values...; options...)
    end
    function make_of(::Type{T}, value) where {T}
        return T(value)
    end
    struct Grid{T,C}
        values::Vector{T}
        kind::C
        function Grid{T}(values, kind) where {T}
            return new{T,typeof(kind)}(values, kind)
        end
    end
    function Grid{T}(values::AbstractVector) where {T}
        return Grid{T}(values, 0)
    end
    function Grid(values::AbstractVector)
        return Grid{Int}(values, 0)
    end
    struct Plain{T,C}
        value::T
        kind::C
    end
    Plain{T}(value) where {T} = Plain{T,Int}(value, 0)
    Plain{Int}(value::String) = "Int of a text"
    struct Bare{T,C}
        value::T
        kind::C
    end
    abstract type Item end
    struct Label <: Item
        text::String
    end
    struct Limited{T<:Item,S,C}
        value::T
        list::Vector{S}
        kind::C
    end
    Limited{T}(value::T) where {T<:Item} = Limited{T,Int,Int}(value, [1], 1)
    Limited{T,S}(value::T; kind = 'a') where {T<:Item,S} = Limited{T,S,typeof(kind)}(value, S[], kind)
    """

const GRID_CALLS = [
    "make(Grid{Int}, [1, 2])", "make(Grid{Int}, [1, 2], \"a\")", "make(Grid{Float64}, [1.5])", "make(Grid{Int}, \"a\")", "make(Grid{Int}, 1)", "make(Grid{Int}, [1], 2, 3)", "make(Grid, [1, 2])",
    "make(open_value(Grid{Int}), open_value([1, 2]))", "make(Any[Grid{Int}, Plain][1], [3])", "make_of(Grid{Int}, [1])", "make_of(open_value(Grid{Int}), [1])", "make_keyed(Grid{Int}, [1])",
    "make(Plain{Int}, 1)", "make(Plain{Float64}, 1)", "make(Plain{Int}, \"a\")", "make(Plain{String}, \"a\")", "make(Plain{Int}, 1, 2)", "make(Plain{Int,Int}, 1, 2)", "make(Plain{Int,Int}, 1)", "make(Plain, 1)", "make(Plain, 1, 2)",
    "make(Bare{Int}, 1, 2)", "make(Bare{Int}, 1)", "make(Bare{Int,Any}, 1, 2)",
    "make(Limited{Label}, Label(\"a\"))", "make(Limited{Label}, 1)", "make(Limited{Label,Int}, Label(\"a\"))", "make_keyed(Limited{Label,String}, Label(\"a\"); kind = 2)", "make(Limited{Item}, Label(\"a\"))"]

@testset "a type with only its first types in braces as a function" begin
    @test find_call_differences(GRIDS, ["repr(open_value($call))" for call in GRID_CALLS]) == []
end

"Calls where a variable holds a list type, whose constructors are methods of the library, beside a type with its first types."
const LIST_CALLS = ["make(Vector{Int}, [1, 2])", "make(open_value(Vector{Int}), open_value([1, 2]))", "make(Vector{Float64}, [1, 2])", "make(Vector{Any}, 1:3)", "make(Vector, [1, 2])", "make_of(Vector{Int}, [1])",
                    "make_keyed(Vector{Int}, [1])", "make(Any[Grid{Int}, Vector{Int}][2], [3])", "make(Any[Grid{Int}, Vector{Int}][1], [3])", "make(Vector{Grid{Int}}, Any[Grid{Int}([1])])", "make(Vector{Int}, [\"a\"])"]

@testset "a list type in a variable calls the methods of the library" begin
    # Julia writes the closest methods behind the first line of a `MethodError`.
    @test compare_bodies(CALL_LIBRARY, GRIDS, write_body.(LIST_CALLS); forget = text -> replace(text, r"(MethodError: [^\n]*)\n.*"s => s"\1")) == []
end

@testset "random calls of types with only their first types in braces select the constructor as in stock Julia" begin
    differences, counts = compare_called_types(Xoshiro(1), 24; make_struct = make_partial_struct)
    @test differences == []
    @test counts["a call"] > 120
end
