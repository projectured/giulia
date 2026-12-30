# Two faults that programs with an own method of `convert` showed. Stock Julia gives the results.
#
# Fault 264: the method of `convert` for a tuple converts each part. When the own method for the type of a part gives a value of another type, Giulia called `convert` for the tuple one more time. A method that returns its argument then gave a `StackOverflowError`, and a method that returns a value of a third type gave a `MethodError`.
#
#   Base.convert(::Type{Radius}, value::Int) = 0.5;  Tuple{Int,Radius}[(1, value)]     Julia: TypeError
#
# Fault 265: a dictionary converts a new key, and the key that comes out is not equal to the given one. Giulia throws an `ArgumentError` (`make_key` in library/library/set.gl), stock Julia 1.12 a `TypeError`.
#
#   Base.convert(::Type{Radius}, value::Float64) = Radius(value);  Dict{Radius,Int}()[1.5] = 1
#
#   julia --project test/runtests.jl test/adversarial/OwnConvertOfValues.jl

include("programs/PlacePrograms.jl")

const OWN_CONVERT_PROGRAM = """
    struct Width
        value::Float64
    end
    struct Depth
        value::Float64
    end
    struct Radius
        value::Float64
    end
    function Base.convert(::Type{Radius}, value::Float64)
        return Radius(value)
    end
    function Base.convert(::Type{Width}, value::Int)
        return 0.5
    end
    function Base.convert(::Type{Depth}, value::Int)
        return value
    end
    function use_value(name::String)
        if name == "a part of a tuple"
            pairs = Tuple{Int,Width}[]
            push!(pairs, (1, hide(3)))
        elseif name == "a part of a tuple of three"
            triples = Tuple{Int,Width,String}[]
            push!(triples, (1, hide(3), "a"))
        elseif name == "a part that comes back"
            depths = Tuple{Int,Depth}[]
            push!(depths, (1, hide(3)))
        elseif name == "a literal with a part that comes back"
            return Tuple{Int,Depth}[(1, hide(3))]
        elseif name == "an element"
            widths = Width[]
            push!(widths, hide(3))
        elseif name == "a part that fits"
            fits = Tuple{Int,Radius}[]
            push!(fits, (1, hide(1.5)))
        elseif name == "a key"
            entries = Dict{Radius,Int}()
            entries[1.5] = 1
        elseif name == "an open key"
            counts = Dict{Radius,Int}()
            counts[hide(1.5)] = 1
        elseif name == "a key of its own type"
            numbers = Dict{Radius,Int}()
            numbers[Radius(1.5)] = 1
        end
        return nothing
    end
    function try_value(name::String)::String
        try
            use_value(name)
            return "a value"
        catch exception
            exception isa MethodError && return "MethodError"
            exception isa TypeError && return "TypeError"
            exception isa ArgumentError && return "ArgumentError"
            return "another exception"
        end
    end
    """

@testset "an own `convert` in a tuple and for a key" begin
    names = ["a part of a tuple", "a part of a tuple of three", "a part that comes back", "a literal with a part that comes back", "an element", "a part that fits", "a key", "an open key", "a key of its own type"]
    @test find_differences(PLACE_START * OWN_CONVERT_PROGRAM, ["try_value" => name for name in names]; known_text = PLACE_LIBRARY) == []
end
