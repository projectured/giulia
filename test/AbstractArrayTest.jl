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

# The type of the test is a value that only the run knows, also a type above an array.
@testset "a test with `isa` against a type that only the run knows, for each value and each type" begin
    types = ["AbstractArray", "AbstractVector{Int}", "AbstractVector{Any}", "AbstractVector{Item}", "AbstractArray{Int,2}", "AbstractArray{Int,3}", "Vector", "Vector{Int}",
             "Track", "Track{Int}", "Series", "Series{Int}", "Steps", "Union{Nothing,AbstractVector{Int}}", "Union{AbstractMatrix{Int},String}", "Any", "Int"]
    program = ARRAY_TYPE_PROGRAM * """
        struct Declared
            type::Any
        end
        function list_values()::Vector{Any}
            return Any[$(join(ARRAY_VALUES, ", "))]
        end
        function list_types()::Vector{Any}
            return Any[$(join(types, ", "))]
        end
        @noinline function check_part(value, declared::Declared)
            if value isa declared.type && value isa AbstractVector
                return string("a list of ", length(value))
            end
            return string(value isa declared.type)
        end
        function run_values(text::String)
            shown = text
            for type in list_types()
                for value in list_values()
                    shown = string(shown, value isa type, " ")
                end
                shown = string(shown, [1] isa type, Track{Int}([4]) isa type, Steps(2) isa type, Grid{Int}([1], 1) isa type, "; ")
            end
            return shown
        end
        function run_parts(text::String)
            shown = text
            for type in list_types()
                for value in Any[[1, 2], Item[Label(3)], Track{Int}([4, 5]), Any[1], 3, "text", nothing]
                    if !(value isa AbstractVector) || value isa Vector
                        shown = string(shown, check_part(value, Declared(type)), "; ")
                    end
                end
            end
            return shown
        end
        function run_order(text::String)
            shown = text
            for one in list_types()
                for other in list_types()
                    shown = string(shown, one <: other, " ")
                end
            end
            return shown
        end
        """
    @test find_differences(program, ["run_values" => "", "run_parts" => "", "run_order" => ""]) == []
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

@testset "a type as an argument selects a method that names an abstract type of the arrays" begin
    types = ["AbstractArray{Int,1}", "AbstractArray{Int,2}", "AbstractArray{Int,3}", "AbstractVector{Any}", "AbstractVector{Label}", "AbstractMatrix{String}", "Track{Int}", "Track{Label}", "Steps", "Series{Int}",
             "Grid{Int}", "Grid{String}", "Block{Any}", "Block{Int}", "Vector{Int}", "Vector{Any}", "Vector{AbstractVector{Int}}", "Int", "Label", "Track", "Series", "Vector"]
    program = ARRAY_TYPE_PROGRAM * """
        function show_type(type::DataType)::String
            return string(type)
        end
        function name_family(::Type{<:AbstractVector})
            return "vector"
        end
        function name_family(::Type{<:AbstractMatrix{Int}})
            return "matrix of Int"
        end
        function name_family(::Type{<:AbstractArray{T,3}}) where {T}
            return string("three dimensions of ", typeof(T[]))
        end
        function name_family(::Type{AbstractVector{Int}})
            return "the type itself"
        end
        function name_family(::Type{T}) where {T}
            return string("another type ", show_type(T))
        end
        function find_element(::Type{<:AbstractVector{T}}) where {T}
            return typeof(T[])
        end
        function find_element(::Type{T}) where {T<:AbstractMatrix}
            return T
        end
        function find_element(type)
            return "none"
        end
        # A type and an array in one call: the word of the 1 in `AbstractArray{T,1}` stands beside the types.
        function fits(::Type{T}, items::AbstractVector{T}) where {T}
            return string("elements of ", show_type(T))
        end
        function fits(::Type{A}, items::A) where {A<:AbstractVector}
            return string("an array of ", show_type(A))
        end
        function fits(type, items)
            return "no"
        end
        function run_types(text::String)
            shown = text
            for type in Any[$(join(types, ", "))]
                shown = string(shown, name_family(type), ", ", find_element(type), "; ")
            end
            return string(shown, $(join(("name_family($type), find_element($type)" for type in types), ", ")))
        end
        function run_pairs(text::String)
            shown = text
            for type in Any[Int, String, Any, Label, Vector{Int}, Track{Int}, Steps, AbstractVector{Int}]
                for items in Any[[1], ["a"], Any[1], Track{Int}([4]), Steps(2), [[1]], Grid{Int}([1], 1), 3]
                    shown = string(shown, fits(type, items), "; ")
                end
            end
            return string(shown, fits(Int, [1]), fits(Vector{Int}, [1]), fits(Int, Steps(2)), fits(Steps, Steps(2)), fits(String, Steps(2)))
        end
        """
    for is_direct in (false, true)
        @test find_differences(compile_program(program; is_direct), program, ["run_types" => "", "run_pairs" => ""]) == []
    end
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

"Lists of the program, and values that hold them. Each one is printed with its exact type and as a value of the type `Any`."
const PRINTED_LISTS = ["Steps(3)", "Steps(0)", "Steps(25)", "Track{String}([\"a\", \"b\"])", "Track{Int32}(Int32[1, 2])", "Track{Int}(Int[])", "Track{Any}(Any[1, \"a\", nothing])",
                       "Track{Union{Nothing,Int}}(Union{Nothing,Int}[1, nothing])", "Track{Tuple{Int,Float64}}([(1, 2.5)])", "Track{Label}([Label(1)])", "Track{Bool}([true])", "Track{Symbol}([:a])",
                       "Track{Track{Int}}([Track{Int}([1])])", "Track{Vector{Int}}([[1], [2]])", "[Steps(1), Steps(2)]", "[Track{Int32}(Int32[1])]", "[Track{Bool}([true]), Track{Bool}([false])]",
                       "Any[Steps(2), Track{Float32}([1.5f0])]", "AbstractVector{Int32}[Int32[1], Track{Int32}(Int32[2])]", "AbstractVector{Any}[Any[1], Track{Any}(Any[2])]", "AbstractVector[Any[1], Track{Any}(Any[2])]",
                       "Series{Int}[Steps(2)]", "(Steps(2), 1)", "(items = Steps(2), count = 1)", "Frame{Int,Steps}(Steps(2), 1)", "Chain([1, 2])", "Any[Marked([1, 2]), Steps(1)]", "Track{Marked}([Marked([1])])"]

@testset "the print of an own list is that of an array" begin
    program_text = ARRAY_TYPE_PROGRAM * LIST_METHODS * """
        mutable struct Chain <: AbstractVector{Any}
            items::Vector{Any}
        end
        function Chain(items::Vector{Int})
            chain = Chain(Any[])
            for item in items
                push!(chain.items, item)
            end
            push!(chain.items, chain)
            return chain
        end
        struct Marked <: AbstractVector{Int}
            items::Vector{Int}
        end
        function size(items::Union{Chain,Marked})
            return (length(items.items),)
        end
        function Base.getindex(items::Chain, place::Int)
            return items.items[place]
        end
        function Base.getindex(items::Marked, place::Int)
            return items.items[place]
        end
        function Base.show(io::IO, items::Marked)
            print(io, "<", length(items.items), " items>")
        end
        """ * join("""
        function run_$index(text::String)
            value = $value
            return string(value, " ", repr(value), " ", get_open(value), " \$value ", repr(value; context = IOContext(IOBuffer(), :limit => true)))
        end
        """ for (index, value) in enumerate(PRINTED_LISTS)) * """
        function run_wrong_place(text::String)
            try
                throw(BoundsError(Steps(3), 4))
            catch exception
                io = IOBuffer()
                showerror(io, exception)
                return string(String(Base.take!(io)), " ", repr(exception))
            end
        end
        function run_no_item(text::String)
            items = Track{String}(Vector{String}(undef, 2))
            items.values[2] = text
            return string(items, get_open(items))
        end
        """
    program = compile_program(program_text * LIBRARY_METHODS)
    @test find_differences(program, write_for_julia(program_text), [["run_$index" => "" for index in eachindex(PRINTED_LISTS)]; "run_wrong_place" => ""; "run_no_item" => "a"]; is_interpreted = true) == []
    # The text of a `BoundsError` counts the items of a list, also when each list type of the program has an own `show`.
    shown_text = """
        struct Marked <: AbstractVector{Int}
            items::Vector{Int}
        end
        function size(items::Marked)
            return (length(items.items),)
        end
        function Base.getindex(items::Marked, place::Int)
            return items.items[place]
        end
        function Base.show(io::IO, items::Marked)
            print(io, "<", length(items.items), " items>")
        end
        function run_wrong_place(text::String)
            try
                throw(BoundsError(Marked([4, 5]), 3))
            catch exception
                io = IOBuffer()
                showerror(io, exception)
                return string(String(Base.take!(io)), " ", repr(exception))
            end
        end
        """
    @test find_differences(compile_program(shown_text * LIBRARY_METHODS), write_for_julia(shown_text), ["run_wrong_place" => ""]; is_interpreted = true) == []
    # Without a method for the length or for an item, the print ends the run, as each other use of the list does.
    results = run_calls(compile_program(ARRAY_TYPE_PROGRAM * "function run(text::String)\n return string(Steps(3))\nend\nfunction run_open(text::String)\n return string(get_open(Track{Int}([1])))\nend"),
                        ["run" => "", "run_open" => ""])
    @test all(result -> startswith(result.text, "Giulia has no `length` "), results)
end

"The last index of a list, which the library gives. Stock Julia has these methods."
const LAST_INDEX_METHODS = """
    function Base.lastindex(items::A)::Int where {A<:AbstractVector}
        return length(items)
    end
    function Base.lastindex(text::String)::Int
        place = ncodeunits(text)
        while place > 1 && div(Int(codeunit(text, place)), 64) == 2
            place = place - 1
        end
        return place
    end
    """

# The object of an index can be a variable or another value, whose code runs one time.
@testset "an `end` in an index calls `lastindex` for a value of the program" begin
    values = ["Track{Int}([4, 5, 6])", "Steps(4)", "[7, 8]", "Track{String}([\"a\", text])", "Track{Any}(Any[1, text])", "Shelf([Label(1), Label(2)])"]
    program_text = ARRAY_TYPE_PROGRAM * LIST_METHODS * """
        mutable struct Shelf
            labels::Vector{Label}
        end
        struct Names
            text::String
        end
        struct Closed
            size::Int
        end
        struct Holder{A}
            items::A
        end
        struct OpenHolder
            items::Any
        end
        function Base.getindex(shelf::Shelf, place::Int)::Label
            return shelf.labels[place]
        end
        function Base.setindex!(shelf::Shelf, label::Label, place::Int)
            shelf.labels[place] = label
        end
        function Base.setindex!(items::Track{T}, item::T, place::Int) where {T}
            items.values[place] = item
        end
        function Base.lastindex(shelf::Shelf)::Int
            return length(shelf.labels)
        end
        function Base.getindex(names::Names, name::Symbol)::String
            return string(names.text, name)
        end
        function Base.lastindex(names::Names)::Symbol
            if names.text == ""
                error("no name")
            end
            return :last
        end
        function Base.getindex(grid::Grid{T}, row::Int, column::Int)::T where {T}
            return grid.values[(row - 1) * grid.width + column]
        end
        function Base.lastindex(grid::Grid{T}, place::Int)::Int where {T}
            if place == 2
                return grid.width
            end
            return div(length(grid.values), grid.width)
        end
        function note(calls::Vector{String}, name::String, value::T)::T where {T}
            push!(calls, name)
            return value
        end
        function note_open(calls::Vector{String}, name::String, value)
            push!(calls, name)
            return value
        end
        function read_last(value::T) where {T}
            return value[end]
        end
        function read_open_last(value)
            return value[end]
        end
        function read_held_last(holder)
            return holder.items[end]
        end
        function run_variable(text::String)
            shown = ""
            $(join(("items_$index = $value\n shown = string(shown, items_$index[end], items_$index[end - 1], read_last($value), read_held_last(Holder($value)), \"; \")\n" for (index, value) in enumerate(values))))
            return shown
        end
        function run_value(text::String)
            calls = String[]
            shown = string($(join(("note(calls, \"$index\", $value)[end], ($value)[end - 1], Holder($value).items[end]" for (index, value) in enumerate(values)), ", ")))
            return string(shown, calls)
        end
        function run_open(text::String)
            shown = ""
            calls = String[]
            for value in Any[$(join(values, ", ")), text, (1, 2.5), (a = 1, b = text)]
                shown = string(shown, value[end], read_open_last(value), read_held_last(OpenHolder(value)), get_open(value)[end], note_open(calls, "open", value)[end], "; ")
            end
            return string(shown, calls)
        end
        function run_changes(text::String)
            calls = String[]
            track = Track{Int}([1, 2, 3])
            shelf = Shelf([Label(1), Label(2)])
            track[end] = 7
            shelf[end] = Label(8)
            note(calls, "track", track)[note(calls, "index", end - 1)] = note(calls, "value", 9)
            note(calls, "shelf", shelf)[end - 1] = note(calls, "label", Label(5))
            get_open(track)[end - 2] = 6
            return string(track.values, shelf.labels, calls)
        end
        function run_inner(text::String)
            calls = String[]
            steps, track = Steps(3), Track{Int}([1, 2, 3, 2])
            return string(track[steps[end]], track[track[end]], note(calls, "a", track)[note(calls, "b", steps)[end] - 3 + end], note(calls, "c", track)[note(calls, "d", track)[end - 1] + end - 5], calls)
        end
        function run_grid(text::String)
            calls = String[]
            grid = Grid{Int}([1, 2, 3, 4, 5, 6], 3)
            return string(grid[end, end], grid[1, end], grid[end, 1], note(calls, "grid", grid)[end - 1, end - 1], get_open(grid)[end, end], calls)
        end
        function run_other_index(text::String)
            return string(Names(text)[end], get_open(Names(text))[end])
        end
        function run_missing(text::String)
            shown = ""
            for value in Any[Closed(1), :a, nothing, Closed]
                for read in Function[() -> read_open_last(value), () -> get_open(value)[end - 1], () -> string(read_held_last(Holder(value)))]
                    try
                        shown = string(shown, read())
                    catch exception
                        shown = string(shown, exception isa MethodError)
                    end
                end
            end
            try
                return string(read_last(Closed(1)))
            catch exception
                return string(shown, exception isa MethodError)
            end
        end
        # The run process has the last index of a text, of an array and of a tuple.
        function run_plain(text::String)
            shown = ""
            for value in Any[text, (), Int[], [2.5, 1.5], (1, "a"), (a = 1, b = 'c')]
                try
                    shown = string(shown, get_open(value)[end], "; ")
                catch exception
                    shown = string(shown, nameof(typeof(exception)), "; ")
                end
            end
            return shown
        end
        function run_caught(text::String)
            calls = String[]
            try
                return string(note(calls, "closed", get_open(Closed(1)))[note(calls, "index", 1) + end])
            catch exception
                return string(exception isa MethodError, calls)
            end
        end
        """
    program = compile_program(program_text * LIBRARY_METHODS * replace(LAST_INDEX_METHODS, "return text[end]" => "place = ncodeunits(text)\n while place > 1 && div(Int(codeunit(text, place)), 64) == 2\n place = place - 1\n end\n return place"))
    for_julia = write_for_julia(program_text)
    calls = ["run_variable" => "b", "run_value" => "é", "run_open" => "bé", "run_changes" => "", "run_inner" => "", "run_grid" => "", "run_other_index" => "a", "run_other_index" => "", "run_missing" => "",
             "run_plain" => "aé", "run_plain" => "", "run_caught" => ""]
    @test find_differences(program, for_julia, calls) == []
    # Without a method of `lastindex` in the program, the run process gives the last index of a value of the language.
    @test find_differences(ARRAY_TYPE_PROGRAM * "function run(text::String)\n return string(get_open(text)[end], get_open([1, 2])[end], get_open((1, text))[end])\nend", ["run" => "é"]) == []
end

@testset "the functions whose methods can take an `AbstractVector{T}`" begin
    accepted = ["Base.length(items::AbstractVector{T}) where {T}", "Base.length(items::AbstractArray)", "Base.length(items::AbstractArray{T,1}) where {T}", "Base.length(items::A) where {T,A<:AbstractVector{T}}",
                "Base.copy(items::AbstractVector{T}) where {T}", "Base.iterate(items::AbstractVector{T}) where {T}", "Base.getindex(items::AbstractVector{T}, place::Label) where {T}",
                "Base.isequal(items::AbstractVector{T}, others::AbstractVector{T}) where {T}", "Base.hash(items::AbstractVector{T}, seed::UInt64) where {T}", "Base.length(items::Union{Label,AbstractMatrix{Int}})",
                "Base.:(+)(items::AbstractVector{T}, others::AbstractVector{T}) where {T}", "Base.isless(items::AbstractVector{T}, others::AbstractVector{T}) where {T}"]
    refused = ["Base.push!(items::AbstractVector{T}, item::T) where {T}", "Base.pop!(items::AbstractVector{T}) where {T}", "Base.setindex!(items::AbstractVector{T}, item::T, place::Int) where {T}",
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

@testset "an `end` in an index without a fitting method of `lastindex`" begin
    needs_method = "an `end` in an index needs an array, a text or a value with a method of `Base.lastindex`, items gives Track{Int}"
    reads = "function Base.getindex(items::Track{T}, place) where {T}\n return 1\nend\nfunction f(items::Track{Int})\n return items[end]\nend\n"
    @test find_first_errors(reads) == [needs_method]
    @test only(find_first_errors(reads * "function Base.lastindex(label::Label)\n return 1\nend")) == needs_method
    @test find_first_errors(reads * "function Base.lastindex(items::Track{T}) where {T}\n return 1\nend") == []
    @test only(find_first_errors(reads * "function Base.lastindex(items::Track{T}) where {T}\n return items.missing\nend")) |> contains("missing")
    # One of two or more indexes needs a method with the place of the index.
    grid = "function Base.getindex(grid::Grid{T}, row, column) where {T}\n return 1\nend\nfunction f(grid::Grid{Int})\n return grid[1, end]\nend\n"
    @test only(find_first_errors(grid * "function Base.lastindex(grid::Grid{T}) where {T}\n return 1\nend")) |> contains("with a method of `Base.lastindex`, grid gives Grid{Int}")
    @test find_first_errors(grid * "function Base.lastindex(grid::Grid{T}, place::Int) where {T}\n return 1\nend") == []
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
