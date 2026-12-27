# A type parameter that stands for the written type `Tuple` or `NamedTuple`, as in `Shelf{NamedTuple}(options)`, in a method whose code is general. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

# Only the run knows the names of the parts of some of the values.
const WRITTEN_TUPLE_TYPES = """
    function hide(value::Any)::Any
        return value
    end
    function make_values(names)
        parts = Any[]
        for name in names
            push!(parts, string(name))
        end
        return NamedTuple{names}((parts...,))
    end
    struct Shelf{T}
        value::Any
        function Shelf{T}(value) where {T}
            return new{T}(value)
        end
    end
    struct Box{T}
        value::T
    end
    mutable struct Cell{T}
        value::T
        other::Union{Nothing,T}
    end
    function answer(test::Bool)::String
        if test
            return "yes "
        end
        return "no "
    end
    function show_value(value)::String
        if value isa NamedTuple
            return string("names ", length(value), " ")
        elseif value isa Tuple
            return string("tuple ", length(value), " ")
        elseif value isa Box
            return string(name_type(value), "(", show_value(value.value), ") ")
        elseif value isa Cell
            return string(name_type(value), "(", show_value(value.value), show_value(value.other), ") ")
        elseif value isa Shelf
            return string(name_type(value), "(", show_value(value.value), ") ")
        elseif value isa Vector
            text = string(name_type(value), "[")
            for index in 1:length(value)
                text = string(text, show_value(value[index]))
            end
            return string(text, "] ")
        end
        return string(value, " ")
    end
    function name_type(value)::String
        type = typeof(value)
        if type === Shelf{NamedTuple} || type === Box{NamedTuple} || type === Cell{NamedTuple} || type === Vector{NamedTuple}
            return "NamedTuple "
        elseif type === Shelf{Tuple} || type === Box{Tuple} || type === Cell{Tuple} || type === Vector{Tuple}
            return "Tuple "
        elseif type === Shelf{Any} || type === Box{Any} || type === Cell{Any} || type === Vector{Any}
            return "Any "
        elseif type === Box{Box{NamedTuple}} || type === Box{Union{Nothing,NamedTuple}}
            return "another NamedTuple "
        end
        return "another type "
    end
    function test_kept(::Shelf{T}, value)::String where {T}
        test = item -> item isa T
        return string(answer(value isa T), answer(value isa Union{Nothing,T}), answer(value isa Vector{T}), answer(test(value)), answer(T === NamedTuple), answer(T === Tuple))
    end
    function read_kept(shelf::Shelf{T}) where {T}
        return shelf.value::T
    end
    function take_kept(::Shelf{T}, value::T; other = nothing) where {T}
        return string("taken ", answer(other isa T))
    end
    function make_shelf(::Type{T}, value) where {T}
        return Shelf{T}(value)
    end
    function make_boxes(::Type{T}, value) where {T}
        return string(show_value(Box{T}(value)), show_value(Box{Box{T}}(Box{T}(value))), show_value(Box{Union{Nothing,T}}(value)))
    end
    function change_cell(::Type{T}, value) where {T}
        cell = Cell{T}(value, nothing)
        text = show_value(cell)
        cell.other = value
        cell.value = value
        return string(text, show_value(cell))
    end
    function make_arrays(::Type{T}, value) where {T}
        items = T[]
        push!(items, value)
        others = Vector{T}(undef, 1)
        others[1] = value
        return string(show_value(items), show_value(others), show_value(T[value, value]), length(Vector{T}[items]))
    end
    function count_items(items::Vector{T}, value)::String where {T}
        return string(length(items), answer(value isa T))
    end
    function give_back(::Type{T}, value)::T where {T}
        return value
    end
    """
const WRITTEN_TUPLE_VALUES = ["make_values((:left, :right))", "make_values(())", "(left = 1, right = \"x\")", "(1, \"x\")", "()", "((:left, 1),)", "(Any[:left, 1],)", "1", "nothing", "[1]", "NamedTuple[(left = 1,)]", "Tuple[(1,)]"]

@testset "a type parameter stands for the written type `$type`" for type in ("NamedTuple", "Tuple", "Any")
    get_calls(value) = ["show_value(Shelf{$type}($value))", "test_kept(hide(Shelf{$type}(1)), $value)", "show_value(read_kept(hide(Shelf{$type}($value))))",
                        "take_kept(hide(Shelf{$type}(1)), $value)", "take_kept(hide(Shelf{$type}(1)), $value; other = $value)", "show_value(make_shelf(hide($type), $value))",
                        "make_boxes(hide($type), $value)", "change_cell(hide($type), $value)", "make_arrays(hide($type), $value)", "count_items(hide($type[]), $value)",
                        "show_value(give_back(hide($type), $value))"]
    differences = find_call_differences(WRITTEN_TUPLE_TYPES, [call for value in WRITTEN_TUPLE_VALUES for call in get_calls("hide($value)")])
    # `convert(NamedTuple, value)` of Julia takes a tuple of names with their values, and Giulia ends the run. For another tuple, both throw, and Giulia throws a `MethodError`.
    pairs = ["()" => "Tuple{}", "((:left, 1),)" => "Tuple{Tuple{Symbol, Int64}}", "(Any[:left, 1],)" => "Tuple{Vector{Any}}"]
    changes = [call => "Giulia does not change a value of `$name` into `NamedTuple` yet, and Julia does" for (value, name) in pairs for call in get_calls("hide($value)")[[7, 8, 9, 11]]]
    append!(changes, [call => "no method" for call in get_calls("hide((1, \"x\"))")[[7, 8, 9, 11]]])
    @test issetequal(differences, type == "NamedTuple" ? changes : [])
end

@testset "a type parameter whose value is a tuple in the place of an open type stays without a type" begin
    calls = ["test_type(hide($value), 1)" for value in ("(1, 2)", "()", "(left = 1,)", "make_values((:left, :right))")]
    text, runs = make_call_program(WRITTEN_TUPLE_TYPES * "function test_type(value::T, other)::String where {T}\n    return answer(other isa T)\nend\n", calls)
    reason = "a type parameter as a type, when its value is a tuple in the place of an open type, is not in the language yet"
    @test [(result.outcome, result.text) for result in run_calls(compile_program(text), runs)] == fill((Giulia.stopped, reason), 4)
end
