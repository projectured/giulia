# The abstract types of the arrays: `AbstractArray{T,N}`, `AbstractVector{T}` and `AbstractMatrix{T}`, which stand above each `Vector{T}` and above the own array types of a program.
# Each run is compared with stock Julia. `TypeParameterTest.jl` compares the rule of the subtypes for random types.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const ARRAY_TYPE_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Track{T} <: AbstractVector{T}
        values::Vector{T}
    end
    abstract type Series{T} <: AbstractVector{T} end
    struct Steps <: Series{Int}
        last::Int
    end
    struct Grid{T} <: AbstractMatrix{T}
        values::Vector{T}
        width::Int
    end
    struct Block{T} <: AbstractArray{T,3}
        values::Vector{T}
    end
    struct Frame{T,A<:AbstractVector{T}}
        items::A
        first::T
    end
    @noinline function get_open(value)
        return value
    end
    """

"The values that the tests take, with an exact type."
const ARRAY_VALUES = ["[1, 2]", "[\"a\"]", "Any[1, \"b\"]", "Item[Label(3)]", "[Label(1), Label(2)]", "[[1], [2]]", "Track{Int}([4, 5])", "Track{Any}(Any[4])", "Track{Label}([Label(4)])", "Steps(3)",
                      "Grid{Int}([1, 2], 2)", "Grid{String}([\"a\"], 1)", "Block{Int}([1])", "3", "\"text\"", "nothing", "Label(2)", "(1, 2)"]

"The types that stand in a test with `isa` and at the place of an argument."
const ARRAY_TYPES = ["AbstractVector", "AbstractVector{Int}", "AbstractVector{Any}", "AbstractVector{<:Item}", "AbstractVector{Item}", "AbstractVector{<:Integer}", "AbstractArray", "AbstractArray{Int}",
                     "AbstractArray{Int,1}", "AbstractArray{<:Any,1}", "AbstractArray{<:Item,1}", "AbstractArray{Int,2}", "AbstractArray{<:Any,2}", "AbstractArray{Int,3}", "AbstractArray{<:Any,3}",
                     "AbstractMatrix", "AbstractMatrix{Int}", "AbstractMatrix{<:AbstractString}", "AbstractVector{<:AbstractVector{Int}}", "AbstractVector{Vector{Int}}", "Series", "Series{Int}", "Track",
                     "Track{<:Integer}", "Union{Nothing,AbstractVector{Int}}", "Union{AbstractMatrix{Int},String}"]

@testset "a test with `isa` and the selection of a method, for each value and each type" begin
    program = ARRAY_TYPE_PROGRAM * "function list_values()::Vector{Any}\n return Any[$(join(ARRAY_VALUES, ", "))]\nend\n"
    for (index, type) in enumerate(ARRAY_TYPES)
        exact = join(("shown = string(shown, accepts_$index($value), get_open($value) isa $type)\n" for value in ARRAY_VALUES))
        program *= """
            function accepts_$index(value::$type)
                return "+"
            end
            function accepts_$index(value)
                return "-"
            end
            function run_$index(text::String)
                shown = text
                for value in list_values()
                    shown = string(shown, value isa $type, accepts_$index(value))
                end
                $exact
                return shown
            end
            """
    end
    @test find_differences(program, ["run_$index" => "" for index in eachindex(ARRAY_TYPES)]) == []
end

@testset "a method with a type parameter takes the type of the elements" begin
    # A general code has no `T` as a value yet, and `typeof(T[])` names it.
    program = ARRAY_TYPE_PROGRAM * """
        function name_items(items::AbstractVector{T}) where {T}
            return string("vector of ", typeof(T[]))
        end
        function name_items(items::AbstractMatrix{T}) where {T}
            return string("matrix of ", typeof(T[]))
        end
        function name_items(items::AbstractArray{T}) where {T}
            return string("array of ", typeof(T[]))
        end
        function name_items(items::AbstractVector{T}) where {T<:Item}
            return string("items of ", typeof(T[]))
        end
        function name_items(items)
            return "a value"
        end
        function name_both(items::A, item::T) where {T,A<:AbstractVector{T}}
            return string(typeof(A[]), " with ", typeof(T[]))
        end
        function name_both(items, item)
            return "no list of this item"
        end
        function find_last(items::AbstractVector{T}, others::Vector{T})::T where {T}
            return others[length(others)]
        end
        function run_exact(text::String)
            return join_texts([$(join(("name_items($value)" for value in ARRAY_VALUES), ", "))], "; ")
        end
        function run_open(text::String)
            shown = text
            for value in Any[$(join(ARRAY_VALUES, ", "))]
                shown = string(shown, name_items(value), "; ")
            end
            return shown
        end
        function run_both(text::String)
            shown = string(name_both([1], 2), name_both([1], "a"), name_both(Track{Int}([1]), 2), name_both(Steps(1), 2), name_both(Steps(1), text))
            for value in Any[[1], Track{Int}([1]), Steps(2), Track{String}([text]), text]
                shown = string(shown, name_both(value, 3), name_both(value, text), "; ")
            end
            return shown
        end
        function run_last(text::String)
            return string(find_last(Track{Int}([1]), [2, 3]), find_last([text], ["a", text]), find_last(Steps(3), [4]))
        end
        """
    @test find_differences(program, ["run_exact" => "", "run_open" => "", "run_both" => "a", "run_last" => "b"]) == []
end

@testset "the types as values, and the types that the run makes" begin
    types = ["AbstractArray{Int,1}", "AbstractArray{Int,2}", "AbstractArray{Int,3}", "AbstractVector{Any}", "AbstractVector{Item}", "AbstractVector{Vector{Int}}", "AbstractMatrix{String}", "Track{Int}",
             "Steps", "Series{Int}", "Grid{Int}", "Block{Any}", "Vector{Int}", "Vector{AbstractVector{Int}}", "Vector{AbstractArray{Int,3}}", "Int"]
    program = ARRAY_TYPE_PROGRAM * """
        function list_types()
            return DataType[$(join(types, ", "))]
        end
        function run_names(text::String)
            shown = text
            for type in list_types()
                shown = string(shown, type, nameof(type), isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), "; ")
            end
            return string(shown, $(join(("$type, nameof($type), isabstracttype($type), isconcretetype($type)" for type in types), ", ")))
        end
        function run_supertypes(text::String)
            shown = string(supertype(Track{Int}), supertype(Steps), supertype(Series{Int}), supertype(Grid{Label}), supertype(Block{Int}), supertype(AbstractVector{Int}), supertype(AbstractArray{Int,3}))
            for type in DataType[Track{Int}, Steps, Series{Int}, Grid{Label}, Block{Int}, AbstractVector{Int}, AbstractArray{Int,3}]
                shown = string(shown, "; ", supertype(type))
            end
            return shown
        end
        function run_below(text::String)
            shown = text
            for type in list_types()
                for other in list_types()
                    shown = string(shown, type <: other)
                end
                shown = string(shown, type <: AbstractVector, type <: AbstractArray, type <: AbstractArray{Int}, type <: AbstractVector{<:Integer}, type <: AbstractMatrix)
            end
            return shown
        end
        function make_track(value::T) where {T}
            return Any[Track{T}([value]), Track{Vector{T}}([[value]]), Frame{T,Vector{T}}([value], value), Frame{T,Track{T}}(Track{T}([value]), value), AbstractVector{T}[], AbstractArray{T,3}[]]
        end
        function name_made(value)
            return "another value"
        end
        function name_made(items::AbstractVector{T}) where {T}
            return string("vector of ", typeof(T[]))
        end
        function name_made(frame::Frame{T,A}) where {T,A}
            return string("frame of ", typeof(T[]), " in ", typeof(A[]))
        end
        function run_made(text::String)
            shown = ""
            for value in Any[text, 3, Label(2), [text]]
                for made in make_track(value)
                    shown = string(shown, typeof(made), " ", name_made(made), " ", made isa AbstractVector{Int}, made isa AbstractVector{<:AbstractString}, "; ")
                end
            end
            return shown
        end
        """
    @test find_differences(program, ["run_names" => "", "run_supertypes" => "", "run_below" => "", "run_made" => "a"]) == []
end

const LIST_METHODS = """
    function size(items::Track{T}) where {T}
        return (length(items.values),)
    end
    function size(items::Steps)
        return (items.last,)
    end
    function Base.getindex(items::Track{T}, place::Int)::T where {T}
        return items.values[place]
    end
    function Base.getindex(items::Steps, place::Int)::Int
        return place
    end
    """

"What a library can have for each own array type with a `size` and a `getindex`. Stock Julia has these methods."
const LIBRARY_METHODS = """
    function Base.length(items::AbstractVector{T})::Int where {T}
        return size(items)[1]
    end
    function Base.:(==)(items::AbstractVector{T}, others::AbstractVector{S})::Bool where {T,S}
        if length(items) != length(others)
            return false
        end
        for place in 1:length(items)
            if items[place] != others[place]
                return false
            end
        end
        return true
    end
    """

"The text for stock Julia, where a method of `size` names the module."
write_for_julia(text) = replace(text, "function size(" => "function Base.size(")

@testset "a method for `AbstractVector{T}` takes each own array type, and the language keeps its own arrays" begin
    values = ["[1, 2]", "[1, 2, 3]", "Any[1, 2]", "Int[]", "Track{Int}([1, 2])", "Track{Any}(Any[1, 2])", "Track{Int}(Int[])", "Steps(2)", "Steps(3)", "Track{String}([\"a\"])"]
    calls = """
        function run_lengths(text::String)
            shown = string($(join(("length($value)" for value in values), ", ")))
            for value in Any[$(join(values, ", "))]
                shown = string(shown, length(value))
            end
            return shown
        end
        function run_equal(text::String)
            shown = string($(join(("$value == $other, $value != $other" for value in values for other in values), ", ")))
            for value in Any[$(join(values, ", "))]
                for other in Any[$(join(values, ", "))]
                    shown = string(shown, value == other, value != other, value == 1)
                end
            end
            return shown
        end
        function find_length(items::AbstractVector{T}) where {T}
            return length(items)
        end
        function find_place(items::AbstractArray, place)
            return items[place]
        end
        function run_places(text::String)
            shown = ""
            for value in Any[[1, 2], Track{Int}([1, 2]), Steps(2), Track{String}(["a", text]), Any[text, 1]]
                shown = string(shown, find_length(value), find_place(value, 2), (value::AbstractVector)[1])
            end
            return shown
        end
        """
    program_text = ARRAY_TYPE_PROGRAM * LIST_METHODS * calls
    program = compile_program(program_text * LIBRARY_METHODS)
    @test find_differences(program, write_for_julia(program_text), ["run_lengths" => "", "run_equal" => "", "run_places" => "b"]) == []
end

@testset "the functions whose methods can take an `AbstractVector{T}`" begin
    accepted = ["Base.length(items::AbstractVector{T}) where {T}", "Base.length(items::AbstractArray)", "Base.length(items::AbstractArray{T,1}) where {T}", "Base.length(items::A) where {T,A<:AbstractVector{T}}",
                "Base.copy(items::AbstractVector{T}) where {T}", "Base.iterate(items::AbstractVector{T}) where {T}", "Base.getindex(items::AbstractVector{T}, place::Label) where {T}",
                "Base.isequal(items::AbstractVector{T}, others::AbstractVector{T}) where {T}", "Base.hash(items::AbstractVector{T}, seed::UInt64) where {T}", "Base.length(items::Union{Label,AbstractMatrix{Int}})"]
    refused = ["Base.push!(items::AbstractVector{T}, item::T) where {T}", "Base.pop!(items::AbstractVector{T}) where {T}", "Base.:(+)(items::AbstractVector{T}, others::AbstractVector{T}) where {T}",
               "Base.isless(items::AbstractVector{T}, others::AbstractVector{T}) where {T}", "Base.setindex!(items::AbstractVector{T}, item::T, place::Int) where {T}",
               "Base.length(items::Vector{T}) where {T}", "Base.length(items::Union{Vector{Int},AbstractMatrix{Int}})", "Base.length(items)"]
    list_messages(head) = find_messages("struct Label\n size::Int\nend\nfunction $head\n return 1\nend")
    @test [head for head in accepted if !isempty(list_messages(head))] == []
    @test [head for head in refused if !any(contains("needs an argument that takes only structs and abstract types of the program"), list_messages(head))] == []
    @test only(list_messages("Base.length(items)")) |> contains("or `Function` or an `AbstractVector{T}`, so that")
end

find_first_errors(text) = unique(last.(find_errors(ask_about(ARRAY_TYPE_PROGRAM * text))))

@testset "an operation that Julia computes from the elements of an own array type needs a method" begin
    for (body, part) in ("items == items" => "Julia needs one for two values below AbstractArray; write `Base.:(==)`", "items == [1]" => "Julia needs one for two values below AbstractArray",
                         "[1] != items" => "Julia needs one for two values below AbstractArray", "isequal(items, items)" => "write `Base.isequal`", "hash(items)" => "Julia needs one for a value below AbstractArray")
        @test only(find_first_errors("function f(items::Track{Int})\n return $body\nend")) |> contains(part)
    end
    @test find_first_errors("function f(items::Track{Int})\n return items == 1\nend") == []
    # The other argument of a comparison has no open type, because Julia finds no winner for two arrays.
    @test only(find_first_errors("function Base.:(==)(items::Track{Int}, other)\n return true\nend")) |> contains("Julia has methods of `Base.:(==)` for the types below AbstractArray")
    @test find_first_errors("function Base.:(==)(items::Track{Int}, other::AbstractVector{T}) where {T}\n return true\nend") == []
    @test find_first_errors("function Base.length(items::Track{T}) where {T}\n return 1\nend\nfunction Base.getindex(items::Track{T}, place) where {T}\n return 1\nend") == []
    # Only the run knows the types here. No `catch` takes this end.
    operations = ["value == other", "value != other", "isequal(value, other)", "hash(value)", "length(value)", "copy(value)", "value[1]", "value + other", "-value", "value < other", "push!(value, 1)", "pop!(value)",
                  "2 * value"]
    program = ARRAY_TYPE_PROGRAM * join(("""
        function run_$index(text::String)
            value = get_open(Track{Int}([1]))
            other = get_open([1])
            try
                $(startswith(operation, "push!") ? "$operation\n return \"done\"" : "return string($operation)")
            catch
                return "caught"
            end
        end
        """ for (index, operation) in enumerate(operations)))
    results = run_calls(compile_program(program), ["run_$index" => "" for index in eachindex(operations)])
    @test [(operation, result.text) for (operation, result) in zip(operations, results) if !(startswith(result.text, "Giulia has no `") && endswith(result.text, " yet, and Julia has one"))] == []
end

@testset "a wrong abstract type of the arrays" begin
    needs_number = "the number of the dimensions of an array is a whole number in the text, as in `AbstractArray{Int,1}`, which is `AbstractVector{Int}`"
    is_type = "a type is `Int`, "
    for (type, part) in ("AbstractArray{Int,N}" => needs_number, "AbstractArray{Int,0x01}" => needs_number, "AbstractArray{Int,-1}" => needs_number, "AbstractArray{Int,String}" => needs_number,
                         "AbstractArray{Int,true}" => needs_number, "AbstractArray{Int,1,2}" => is_type, "AbstractVector{Int,1}" => is_type, "AbstractMatrix{}" => is_type,
                         "AbstractVector{1}" => "no other type takes a value there")
        @test only(find_messages("function f(items::$type)\n return 1\nend")) |> contains(part)
    end
    needs_parts = "needs a type for each type parameter of AbstractArray"
    @test only(find_first_errors("struct Row <: AbstractVector\n size::Int\nend")) |> contains(needs_parts)
    @test only(find_first_errors("struct Row{T} <: AbstractArray{T}\n values::Vector{T}\nend")) |> contains(needs_parts)
    @test only(find_first_errors("function f()\n return subtypes(AbstractVector{Int})\nend")) |> contains("AbstractVector{Int} is a type of the language, and Julia has other types below it")
end
