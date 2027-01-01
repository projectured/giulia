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

"Structs for types with only the first types in the braces, which only the run knows."
const RUN_STRUCTS = """
    find_type(value)::Any = typeof(value)
    # As a document of an editor: the constructor finds each other type.
    struct Parts{A,B,C,D}
        value::A
        first::B
        second::C
        third::D
    end
    function Parts{A}(value, first, second, third) where {A}
        return Parts{A,typeof(first),typeof(second),typeof(third)}(value, first, second, third)
    end
    function make_parts(value, first, second, third)
        return Parts{find_type(value)}(value, first, second, third)
    end
    struct Chain{A,B,C<:Vector{B}}
        value::A
        items::C
    end
    Chain{A}(value) where {A} = Chain{A,Int,Vector{Int}}(value, [1])
    struct Row{S,T<:Vector{S}}
        items::T
    end
    Row{S}(item) where {S} = Row{S,Vector{S}}(S[item])
    struct Listed{A,B}
        first::A
        rest::B
    end
    Listed{A}(first, rest...) where {A} = Listed{A,Any}(first, rest)
    struct Kept{A,B}
        items::B
        is_kept::Bool
        Kept{A,B}(items::B; is_kept = false) where {A,B} = new{A,B}(items, is_kept)
        Kept{A,B}(items::B, size::Int; is_kept = false, depth::Int = 2) where {A,B} = new{A,B}(items, is_kept && size == depth)
    end
    struct Filled{A}
        items::Any
        Filled{A}(first::A, rest::A...; size::Int = 1) where {A} = new{A}((first, rest, size))
        Filled{A}(first::A, other::String; size::Int = 1) where {A} = new{A}((first, other, size))
    end
    make_kept(items::Vector{A}; options...) where {A} = Kept{A,Vector{A}}(items; options...)
    make_sized(items::Vector{A}, sizes...; options...) where {A} = Kept{A,Vector{A}}(items, sizes...; options...)
    make_sure(items::Vector{A}) where {A} = Kept{A,Vector{A}}(items; is_kept = true)
    """

const RUN_CALLS = [
    "Grid{find_type(1)}([1, 2])", "Grid{find_type(1)}([1, 2], 'a')", "Grid{find_type(1.5)}([1.5, 2.5])", "Grid{find_type(1)}([1]; kind = 2)", "Grid{find_type(Label(\"a\"))}([Label(\"b\")])", "Grid{find_type(Label(\"a\"))}([Label(\"b\")], 2)", "Grid{find_type(1)}(1)",
    "Grid{find_type(1)}()", "Grid{find_type(1),find_type('a')}([1], 'a')", "make(Grid{find_type(Label(\"a\"))}, Label[])", "make_of(Grid{find_type('a')}, ['a'])", "make_keyed(Grid{find_type('a')}, ['a'])",
    "Grid{find_type(1)} === Grid{Int}", "Grid{find_type(:a)}", "Grid{find_type(:a)} === Grid{find_type(:b)}", "Grid{find_type(:a)} == Grid{find_type('b')}", "typeof(Grid{find_type(:a)})", "supertype(Grid{find_type(:a)})",
    "Grid([1]) isa Grid{find_type(1)}", "Grid([1]) isa Grid{find_type(1.5)}", "Grid{Int} <: Grid{find_type(1)}", "Grid{find_type(:a),find_type(1)} <: Grid{find_type(:a)}", "Grid{find_type(:a),find_type(1)} <: Grid{find_type('a')}",
    "Plain{find_type(1)}(1)", "Plain{find_type(1)}(\"a\")", "Plain{find_type(\"a\")}(\"a\")", "Plain{find_type(1)}(1, 2)", "Plain{find_type(1),find_type(2)}(1, 2)", "Bare{find_type(1)}(1, 2)", "Bare{find_type('a')}('a', 2)",
    "Limited{find_type(Label(\"a\"))}(Label(\"a\"))", "Limited{find_type(Label(\"a\"))}(1)", "Limited{find_type(Label(\"a\")),find_type(:a)}(Label(\"a\"))",
    "Limited{find_type(Label(\"a\")),find_type(1),find_type(2)}(Label(\"a\"), [1], 2)", "Limited{find_type(Label(\"a\"))}",
    "make_parts(1, \"a\", 'b', nothing)", "make_parts(open_value(:a), open_value(1), 2.5, [1])", "Parts{find_type(1),find_type('a')}(1, 'a', 2, 3)", "Parts{find_type(1),find_type('a'),find_type(2),find_type(3)}(1, 'a', 2, 3)", "Parts{find_type(1),find_type('a')}",
    "Limited{find_type(Label(\"a\")),find_type(1)}(Label(\"a\"); kind = 2)", "Kept{find_type(1),find_type([1])}([1]; is_kept = true)", "Kept{find_type(1),find_type([1])}([1]; wrong = 1)",
    "Kept{find_type(1),find_type([1])}(['a']; is_kept = true)", "Kept{find_type(1),find_type([1])}([1], 3; is_kept = true, depth = 3)", "Kept{find_type(1),find_type([1])}([1], 3; depth = \"a\")",
    "Kept{find_type(1),find_type([1])}([1], 3, 4; is_kept = true)", "make(Kept{find_type('a'),find_type(['a'])}, ['a'])", "make_keyed(Kept{find_type('a'),find_type(['a'])}, ['a'])",
    "make_kept(open_value([1]))", "make_kept(open_value([1]); is_kept = true)", "make_kept(open_value(['a']); wrong = 1)", "make_kept(open_value([1]); is_kept = true, wrong = 1)", "make_sure(open_value([1.5]))",
    "make_sized(open_value([1]), 2; is_kept = true)", "make_sized(open_value([1]); is_kept = true)", "make_sized(open_value([1]), 2, 3; is_kept = true)", "make_sized(open_value([1]), 'a'; is_kept = true)",
    "Filled{find_type(1)}(1; size = 2)", "Filled{find_type(1)}(1, 2; size = 2)", "Filled{find_type(1)}(1, \"a\"; size = 2)", "Filled{find_type(1)}(1, 'a'; size = 2)",
    "Chain{find_type(1)}(2)", "Listed{find_type(1),find_type(2)}(1, 2)", "Listed{find_type(1),find_type(2)}(1, 2, 3)", "Chain{find_type(\"a\")}(\"a\")", "Chain{find_type(1)} === Chain{Int}", "Row{Int}(1)"]

@testset "a type with only its first types in braces, which only the run knows, is a function and a value" begin
    @test find_call_differences(GRIDS * RUN_STRUCTS, ["repr(open_value($call))" for call in RUN_CALLS]) == []
end

"Calls that end the run, each with a part of its text."
const STOPPED_RUN_CALLS = [
    "Limited{find_type(1)}(1)" => "outside of its limit",
    "Row{find_type(1)}(1)" => "with fewer types in its braces than it takes is not in the language yet",
    "Filled{find_type(1)}(1, 2, 3; size = 2)" => "is not in the language yet when its constructor takes any number of values",
    "Listed{find_type(1)}(1, 2, 3)" => "is not in the language yet when its constructor takes any number of values",
]

@testset "such a type ends the run for a type outside of its limit, for a limit that names one of its types, and for a constructor with any number of values" begin
    for (call, text) in STOPPED_RUN_CALLS
        program, runs = make_call_program(GRIDS * RUN_STRUCTS, ["repr(open_value($call))"])
        result = only(run_calls(compile_program(program), runs))
        @test result.outcome == Giulia.stopped && contains(result.text, text)
    end
end

@testset "random calls of types whose first types in braces only the run knows select the constructor as in stock Julia" begin
    differences, counts = compare_called_types(Xoshiro(2), 24; make_struct = make_run_struct)
    @test differences == []
    @test counts["a call"] > 120
end

"Calls where a variable holds a list type, whose constructors are methods of the library, beside a type with its first types."
const LIST_CALLS = ["make(Vector{Int}, [1, 2])", "make(open_value(Vector{Int}), open_value([1, 2]))", "make(Vector{Float64}, [1, 2])", "make(Vector{Any}, 1:3)", "make(Vector, [1, 2])", "make_of(Vector{Int}, [1])",
                    "make_keyed(Vector{Int}, [1])", "make(Any[Grid{Int}, Vector{Int}][2], [3])", "make(Any[Grid{Int}, Vector{Int}][1], [3])", "make(Vector{Grid{Int}}, Any[Grid{Int}([1])])", "make(Vector{Int}, [\"a\"])",
                    "make_empty(Int)", "make_empty(open_value(Grid{Int}))", "make_empty(Any[Int, String][2])", "make_empty(Vector)", "make_empty(Union{Nothing,Int})", "make_empty(Grid)", "make_empty([4])", "make_empty(\"a\")"]

@testset "a list type in a variable calls the methods of the library" begin
    # Julia writes the closest methods behind the first line of a `MethodError`.
    # `make_empty` calls the method of the library for the empty list of a type that only the run knows.
    @test compare_bodies(CALL_LIBRARY, GRIDS * "make_empty(kind) = kind[]\n", write_body.(LIST_CALLS); forget = text -> replace(text, r"(MethodError: [^\n]*)\n.*"s => s"\1")) == []
end

@testset "random calls of types with only their first types in braces select the constructor as in stock Julia" begin
    differences, counts = compare_called_types(Xoshiro(1), 24; make_struct = make_partial_struct)
    @test differences == []
    @test counts["a call"] > 120
end
