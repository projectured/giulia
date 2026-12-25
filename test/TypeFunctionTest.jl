# The functions of the library that take a type: `typemax`, `typemin`, `zero`, `ceil(Int, x)`, `floor(Int, x)` and `eltype`. The program calls each one with a type of the text and with a
# type that only the run knows, and stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const TYPE_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "order.gl", "number.gl", "list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "type.gl"]), "\n")

const TYPE_PROGRAM = """
    abstract type Shape end
    struct Dot <: Shape
        x::Int
    end
    struct Box{T}
        value::T
    end
    struct Track{T} <: AbstractVector{T}
        values::Vector{T}
    end
    function size(items::Track{T}) where {T}
        return (length(items.values),)
    end
    function Base.getindex(items::Track{T}, place::Int)::T where {T}
        return items.values[place]
    end
    struct Total{T}
        values::Vector{T}
    end
    function add_all(total::Total{T})::T where {T}
        sum = zero(T)
        for value in total.values
            sum = sum + value
        end
        return sum
    end
    function open_value(value)::Any
        return value
    end
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end

    function run_limits(text::String)
        parts = String[string(typemax(Int), " ", typemin(Int), " ", typemax(Int32), " ", typemin(Int32), " ", typemax(Float64), " ", typemin(Float64))]
        push!(parts, string(typemax(Int32) isa Int32, typemin(Int32) isa Int32, typemax(Int) >> 1, " ", typemin(Int) ÷ 4, " ", Int(typemax(Int32)), " ", ncodeunits(text) == typemax(Int)))
        for type in Any[Int, Int32, Float64]
            append!(parts, [string(typemax(type)), string(typemin(type)), string(typeof(typemax(type)), typeof(typemin(type)))])
        end
        append!(parts, [try_call(() -> typemax(open_value(String))), try_call(() -> typemin(open_value(Dot))), try_call(() -> typemax(open_value(nothing)))])
        return join_texts(parts, "; ")
    end
    function run_zeros(text::String)
        parts = String[string(zero(Int), " ", zero(Float64), " ", zero(3), " ", zero(2.5), " ", zero(-0.0), " ", zero(Float64) isa Float64)]
        push!(parts, string(add_all(Total([1, 2, ncodeunits(text)])), " ", add_all(Total([0.5, 1.5])), " ", add_all(Total(Float64[])), " ", add_all(Total(Int[]))))
        for value in Any[3, 2.5]
            push!(parts, string(zero(value), " ", typeof(zero(value)), " ", zero(typeof(value))))
        end
        append!(parts, [try_call(() -> zero(open_value("a"))), try_call(() -> zero(open_value(String)))])
        return join_texts(parts, "; ")
    end
    function run_rounds(text::String)
        parts = String[]
        for number in [0.0, -0.0, 0.2, -0.2, 2.5, -2.5, 3.0, 254.5, 1.0e15 + 0.5, -9.223372036854776e18]
            append!(parts, [string(ceil(Int, number), " ", floor(Int, number), " ", ceil(Int, open_value(number)), " ", floor(open_value(Int), number), " ", floor(open_value(Int), open_value(number)))])
            push!(parts, string(typeof(ceil(Int, open_value(number)))))
        end
        for number in [1.0e30, 0.0 / 0.0, 1.0 / 0.0, 9.223372036854776e18]
            append!(parts, [try_call(() -> ceil(Int, number)), try_call(() -> floor(Int, open_value(number)))])
        end
        push!(parts, string(ceil(Int, 5), floor(Int, 7), ceil(Int, open_value(5)), " ", ceil(Int, round(2.0000001; digits = 6)), ceil(Int, round(open_value(2.25); digits = 6))))
        return join_texts(parts, "; ")
    end
    function run_elements(text::String)
        parts = String[string(eltype([1, 2]), eltype(["a"]), eltype(Any[]), eltype(Track([1.5])), eltype("ab"), eltype(3), eltype(2.5), eltype(Dot(1)), eltype(Box(1)))]
        push!(parts, string(eltype(Vector{Int}), eltype(Vector{Vector{String}}), eltype(Track{Dot}), eltype(String), eltype(Int), eltype(Dot), eltype(Shape), eltype(Box{Int}), eltype(Any), eltype(AbstractVector{Dot})))
        push!(parts, string(eltype([1]) === Int, eltype(["a"]) === Int))
        words = Set(["a", text])
        sizes = Dict("a" => 1)
        push!(parts, string(eltype(words), eltype(Set{Int}()), eltype(sizes), eltype(IdDict{Any,Int}()), eltype(keys(sizes)), eltype(values(sizes)), eltype(Ref(2.5))))
        push!(parts, string(eltype(Set{Int}), eltype(IdSet{Any}), eltype(AbstractSet{Dot}), eltype(Dict{String,Int}), eltype(AbstractDict{Symbol,Any}), eltype(Ref{Int}), eltype(AbstractString)))
        for type in Any[Set{Int}, IdSet{Any}, Dict{String,Int}, IdDict{Any,String}, typeof(keys(sizes)), typeof(values(sizes)), Ref{Int}, AbstractString]
            push!(parts, string(eltype(type), " ", eltype(type) isa DataType))
        end
        for value in Any[words, sizes, IdDict{Any,Any}(), keys(sizes), values(sizes), Ref("a")]
            push!(parts, string(eltype(value)))
        end
        for type in Any[Vector{Int}, Vector{Any}, Vector{Shape}, Track{String}, String, Int, Float64, Dot, Shape, Box{Int}, Any, Nothing, Symbol, Char, Bool]
            push!(parts, string(eltype(type), " ", eltype(type) isa DataType))
        end
        for value in Any[[1], Any[1], Shape[Dot(1)], Track(["a"]), "ab", 3, 2.5, Dot(1), Box(1), nothing, :a, 'c', true]
            push!(parts, string(eltype(value)))
        end
        return join_texts(parts, "; ")
    end
    """

"The text for stock Julia, where a method of a function of `Base` names the module."
write_for_julia(text) = replace(text, "function size(" => "function Base.size(")

@testset "the functions that take a type give the results of stock Julia" begin
    calls = ["run_limits" => "", "run_zeros" => "abc", "run_rounds" => "", "run_elements" => ""]
    for is_direct in (false, true)
        @test find_differences(compile_program(string(TYPE_LIBRARY, TEXT_FUNCTIONS, TYPE_PROGRAM); is_direct), write_for_julia(TEXT_FUNCTIONS * TYPE_PROGRAM), calls) == []
    end
end
