# A type with parts that only the run knows, such as `Tuple{Int,keytype(items)}`, `Union{Nothing,typeof(value)}` and `Vector{T}(undef, 2)` with a type in the variable `T`: it is the type that stock
# Julia makes, and a list of such a type takes the same values.

load_helpers("TypeParameterComparison")
using Random: Xoshiro

const OPEN_VALUE = """
    function open_value(value)::Any
        return value
    end
    function fill_two(kind, value)
        return kind{Int,typeof(value)}
    end
    """

const PART_CALLERS = RUN_PART_TYPES * OPEN_VALUE * """
    struct Box{T}
        value::T
    end
    struct Two{A,B}
        first::A
        second::B
    end
    function get_entry(items::AbstractDict)
        return Tuple{Int,keytype(items)}
    end
    function get_open(value)
        return Union{Nothing,typeof(value)}
    end
    function get_lists(value)
        return (Vector{typeof(value)}, Tuple{Vararg{Vector{typeof(value)}}})
    end
    function get_kind(value)
        return value isa Int ? Int : String
    end
    function make_empty(value)
        return Vector{Tuple{Int,get_kind(value)}}()
    end
    function make_room(values)
        T = eltype(values)
        room = Vector{T}(undef, 2)
        room[1] = values[1]
        return (length(room), room[1], typeof(room), Tuple{Int,T})
    end
    function copy_items(value, items)
        return Vector{Box{typeof(value)}}(items)
    end
    item_type(::Type{Two{K,V}}) where {K, V} = Tuple{K,V}
    """

const PART_CALLS = [
    "get_entry(Dict(\"a\" => 1))", "get_entry(open_value(Dict('a' => 1)))", "get_open(1)", "get_open(open_value(\"a\"))", "get_open(nothing)", "nothing isa get_open(1)", "get_lists(open_value(1))",
    "([1], [2]) isa get_lists(open_value(1))[2]", "([1], 2) isa get_lists(open_value(1))[2]", "make_empty(open_value(1))", "make_empty(\"a\") isa Vector{Tuple{Int,String}}", "make_room([3, 4])",
    "make_room(open_value([\"a\"]))", "make_room(Any[Box(1)])", "make_room(open_value([Box(1)]))", "copy_items(1, [Box(1), Box(2)])", "typeof(copy_items(open_value('a'), Any[Box('b')]))", "fill_two(Tuple, \"a\")",
    "fill_two(Union, \"a\")", "fill_two(Union, 1)", "fill_two(Two, 1)", "item_type(Two{Int,String})", "item_type(typeof(open_value(Two(1, 'a'))))", "Tuple{typeof(open_value(1)),Vararg{String}}",
    "Tuple{Vararg{eltype(open_value(Any[]))}}", "Union{Any,typeof(open_value(1))}", "Tuple{Int,typeof(open_value(\"a\"))} == Tuple{Int,String}", "Union{typeof(open_value(\"a\")),Nothing} === Union{Nothing,String}",
    "Union{Int,typeof(open_value(\"a\"))}[]", "Union{Int,typeof(open_value(\"a\"))}[1, \"b\"]", "typeof(Tuple{Int,typeof(open_value(\"a\"))}[])", "Tuple{Int,typeof(open_value(\"a\"))}[(1, \"b\")]"]

@testset "a tuple type, a union and a new list with a part that only the run knows" begin
    @test find_call_differences(PART_CALLERS, ["repr(open_value($call))" for call in PART_CALLS]; library = RUN_PART_LIBRARY) == []
    # Julia has the first two types, and it throws for the third one. Giulia ends the run with a message that names the reason.
    ends = ["Tuple{Int,open_value(3)}", "fill_two(NamedTuple, 1)", "Tuple{open_value(Union{})}"]
    text, runs = make_call_program(OPEN_VALUE, ["string($call === Int)" for call in ends])
    results = run_calls(compile_program(text), runs)
    @test [(result.outcome, result.text) for result in results] == [
        (Giulia.stopped, "the value 3 in braces at the place of a type is not in the language yet"),
        (Giulia.stopped, "types in the braces of NamedTuple, when only the run knows this name, are not in the language yet"),
        (Giulia.stopped, "a type of a tuple with a part `Union{}`, which Julia refuses with an `ErrorException`, is not in the language yet")]
end

const ENTRY_TYPES = OPEN_VALUE * """
    struct Headers{K,V}
        entries::Vector{Tuple{K,V}}
    end
    eltype(::Type{Headers{K,V}}) where {K, V} = Tuple{K,V}
    function copy_entries(headers)
        entries = Vector{eltype(headers)}()
        for entry in headers.entries
            push!(entries, entry)
        end
        return entries
    end
    """

const ENTRY_BODIES = write_body.(["eltype(Headers{Int,String})", "eltype(Headers([(1, \"a\")]))", "eltype(typeof(open_value(Headers([(1, \"a\")]))))", "eltype(open_value(Headers([('a', 2.5)])))",
    "eltype(Headers{Any,Union{Nothing,Int}})", "typeof(copy_entries(Headers([(1, \"a\")])))", "copy_entries(open_value(Headers([(1, \"a\")])))", "typeof(copy_entries(open_value(Headers([(1, \"a\")]))))",
    "eltype([1])", "eltype(open_value([1]))", "eltype(Dict(1 => 'a')) == Pair{Int,Char}"])

@testset "a method for `eltype` of the library gives a tuple type with the type parameters of its value" begin
    @test compare_compiled_bodies(CALL_LIBRARY, ENTRY_TYPES, ENTRY_BODIES, false, "import Base: eltype\n", identity) == []
end

@testset "random types with parts that only the run knows are the types of the text" begin
    differences, counts = compare_types_with_run_parts(Xoshiro(1), 40)
    @test differences == []
    @test counts["a stop"] < 10
end
