# `convert(T, value)`: the language gives back a value that has the type and changes numbers and characters, and a method of the program takes each other call. Each call is compared with stock
# Julia: with the type and the value in the text, and with a type or a value that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const CONVERT_PROGRAM = """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    struct Radius
        size::Float64
    end
    struct Spot{T}
        value::T
    end
    struct Holder
        value::Any
    end
    function Base.convert(::Type{Radius}, value::Real)
        return Radius(value)
    end
    function Base.convert(::Type{Shape}, value::Int)
        return Circle(value)
    end
    function Base.convert(::Type{Shape}, value::Square)
        return Square(value.size + 100)
    end
    function Base.convert(::Type{Spot{T}}, value::T) where {T}
        return Spot{T}(value)
    end
    function Base.convert(::Type{Int}, value::Circle)
        return value.size
    end
    function Base.convert(::Type{T}, value::Radius) where {T<:AbstractFloat}
        return convert(T, value.size)
    end
    function Base.convert(::Type{Holder}, value)
        return Holder(value)
    end
    function Base.convert(::Type{Union{Circle,Radius}}, value::Char)
        return Circle(1)
    end
    function Base.convert(::Type{String}, value::Shape)
        return "a shape"
    end
    struct Mark
        size::Int
    end
    function Base.convert(::Type{Mark}, value::Union{Int,Mark})
        return Mark(100)
    end
    function hide(value::Any)::Any
        return value
    end
    function change(::Type{T}, value) where {T}
        return convert(T, value)
    end
    function tell(value)
        if value isa Tuple{Int,Int}
            return string(value, " two numbers")
        end
        return string(value, " ", typeof(value))
    end
    """

# The types of the texts that `convert` gets, and the values.
const MADE_TYPES = ["Int", "Float64", "Float32", "UInt8", "Bool", "Char", "Any", "Real", "Shape", "Circle", "Radius", "String", "Symbol", "Nothing", "Spot{Int}", "Union{Nothing,Int}",
                    "Union{Nothing,Radius}", "Union{Nothing,Shape}", "Holder", "Union{Nothing,Holder}", "Union{Circle,Radius}", "Union{Nothing,Circle,Radius}", "Union{Nothing,Int,String}",
                    "Vector{Int}", "Tuple{Int,Int}", "Mark"]
const CHANGED_VALUES = ["1", "300", "2.5", "3.0f0", "UInt8(5)", "'a'", "true", "\"text\"", ":name", "nothing", "Circle(4)", "Square(5)", "Radius(6.0)", "Spot{Int}(7)", "Holder(8)", "Mark(9)", "[1, 2]", "(1, 2)"]
# `Real('a')` has a method in Julia, which throws another exception.
is_compared(type, value) = !(type == "Real" && value == "'a'")

const JULIA_PROGRAM = define_in_julia(CONVERT_PROGRAM)

"Whether stock Julia finds a method for each `convert` behind the call. For another pair of a text, the compiler has an error."
function fits_in_julia(type, value)
    try
        Base.invokelatest(() -> Core.eval(JULIA_PROGRAM, Meta.parse("convert($type, $value)")))
        return true
    catch exception
        return exception isa InexactError
    end
end

@testset "a convert gives what stock Julia gives" begin
    pairs = [(type, value) for type in MADE_TYPES for value in CHANGED_VALUES if is_compared(type, value)]
    @test find_call_differences(CONVERT_PROGRAM, ["tell(convert($type, hide($value)))" for (type, value) in pairs]) == []
    @test find_call_differences(CONVERT_PROGRAM, ["tell(convert(hide($type), $value))" for (type, value) in pairs]) == []
    @test find_call_differences(CONVERT_PROGRAM, ["tell(change($type, $value))" for (type, value) in pairs if fits_in_julia(type, value)]) == []
    @test find_call_differences(CONVERT_PROGRAM, ["tell(convert($type, $value))" for (type, value) in pairs if fits_in_julia(type, value)]) == []
    # The language selects no method with type parameters by the types in a tuple.
    @test find_call_differences(CONVERT_PROGRAM, ["tell(change(hide($type), hide($value)))" for (type, value) in pairs if value != "(1, 2)"]) == []
end

@testset "the errors of a convert" begin
    check(text) = [message for (_, _, message) in find_errors(ask_about(CONVERT_PROGRAM * text))]
    @test check("function find()\n return convert(Circle, 1)\nend") == ["there is no method convert(Type{Circle}, Int); the language changes only numbers, characters and values that have the type, so this call needs a method such as `Base.convert(::Type{Circle}, value::Int)`"]
    @test check("function find()\n return convert(1, 2)\nend") == ["the first value of `convert` is a type, the value gives Int"]
    @test check("function find()\n return convert(Int)\nend") == ["`convert` needs a type and a value, as in `convert(Float64, value)`"]
    refused = "takes a value of"
    for method in ["(::Type{Int}, value::Float64)", "(::Type{T}, value::Int) where {T}", "(::Type{Any}, value)", "(::Type{String}, value)"]
        @test_throws refused check("function Base.convert$method\n return 1\nend")
    end
    @test_throws "has a type and a value" check("function Base.convert(value::Circle)\n return 1\nend")
    @test_throws "has a type and a value" check("function Base.convert(type, value::Circle)\n return 1\nend")
end

# A method for `Type{Tuple{A,B}}` or `Type{Box{T}}` can win only at a place whose type is below `Tuple` or `Box`. So no other place gets the call.
@testset "a method for a type with braces counts only for the types below it" begin
    program = ask_about("""
        struct Box{T}
            value::T
        end
        function Base.convert(::Type{Tuple{A,B}}, parts::Tuple)::Tuple{A,B} where {A, B}
            return (convert(A, parts[1]), convert(B, parts[2]))
        end
        function Base.convert(::Type{Box{T}}, value::Int)::Box{T} where {T}
            return Box{T}(value)
        end
        function give_text(value::Any)::String
            return value
        end
        function give_pair(value::Any)::Tuple{Float64,Int}
            return value
        end
        function give_box(value::Any)::Union{Nothing,Box{Float64}}
            return value
        end
        """)
    @test find_errors(program) == []
    @test [contains(get_answer(program, Compiler.ASK_BODY, "$name(Any)"), "language %placed(") for name in ("give_text", "give_pair", "give_box")] == [false, true, true]
end
