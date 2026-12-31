# `parse(T, value)` and `tryparse(T, value)` when only the run knows the type or the value, for a character, and for a type of the program. The library has a method for each type of numbers
# (`library/parse.gl`), and the run selects it. `NumberTextTest.jl` has the calls with a known type and a known text. Stock Julia runs the same program.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const OPEN_TYPES = ["Int", "Int32", "Int16", "Int8", "UInt64", "UInt32", "UInt16", "UInt8", "Float64", "Float32", "Bool", "Level"]

const OPEN_NUMBER_TYPES = """
    struct Level
        size::Int
    end
    function Base.parse(::Type{Level}, text::AbstractString)::Level
        return Level(parse(Int, text))
    end
    function Base.tryparse(::Type{Level}, text::AbstractString)::Union{Nothing,Level}
        size = tryparse(Int, text)
        return size === nothing ? nothing : Level(size)
    end
    function hide(value)::Any
        return value
    end
    function read_kind(::Type{T}, value) where {T}
        return parse(T, value)
    end
    function try_kind(::Type{T}, value) where {T}
        return tryparse(T, value)
    end
    function read_whole(value)
        return parse(Int, value)
    end
    function try_float(value)
        return tryparse(Float64, value)
    end
    function find_text(texts::Vector{String}, place::Int)::Union{Nothing,String}
        return place > length(texts) ? nothing : texts[place]
    end
    function describe(value)
        return string(typeof(value), " ", value, "; ")
    end
    function try_call(call::Function)::String
        try
            return describe(call())
        catch exception
            return string("throws ", first(split(sprint(showerror, exception), '\\n')), "; ")
        end
    end
    # The calls with each type, which a type parameter gives, for a value whose type the compiler knows.
    function read_types(value::V)::String where {V}
        parts = String[]
        $(join(("push!(parts, try_call(() -> read_kind($type, value)))\n        push!(parts, try_call(() -> try_kind($type, value)))" for type in OPEN_TYPES), "\n        "))
        return join(parts)
    end
    # The calls with each type in the text and with a type that only the run knows.
    function read_open(value::V)::String where {V}
        parts = String[]
        $(join(("push!(parts, try_call(() -> parse($type, value)))\n        push!(parts, try_call(() -> tryparse($type, value)))" for type in OPEN_TYPES), "\n        "))
        for type in Any[$(join(OPEN_TYPES, ", "))]
            push!(parts, try_call(() -> parse(type, value)))
            push!(parts, try_call(() -> tryparse(type, value)))
        end
        return join(parts)
    end
    """

const KNOWN_VALUES = ["\"12\"", "\"300\"", "\"-1\"", "\"1.5\"", "\"\"", "\"true\"", "\"x\"", "SubString(\"x12\", 2)", "'1'", "'x'"]
const OPEN_VALUES = ["\" 1 \"", "\"1e999\"", "SubString(\"x12\", 2)", "hide(\"12\")", "hide(\"300\")", "hide(SubString(\"x12\", 2))", "hide(nothing)", "hide(:a)", "hide(3)", "hide('1')"]

const OPEN_NUMBER_BODIES = [
    ["return read_types($value)" for value in KNOWN_VALUES]; ["return read_open($value)" for value in OPEN_VALUES];
    ["return string(read_whole(\"12\"), read_whole(SubString(\"x12\", 2)), try_float(\"1.5\"), try_float(\"a\"), read_whole('7'))",
     "return describe(read_whole(nothing))", "return describe(try_float(:a))", "return describe(try_float('1'))",
     "texts = [\"1\", \"a\"]\nreturn string(tryparse(Int, find_text(texts, 1)), tryparse(Int, find_text(texts, 2)))", "return string(parse(Int, find_text([\"1\"], 2)))",
     "return string(parse(Level, \"3\"), tryparse(Level, \"a\"), parse(Level, SubString(\"x12\", 2)).size, tryparse(Level, \"4\"))",
     "return string(map(type -> parse(type, \"1\"), Any[Int, Float64, Level, Bool]), [parse(Int8, text) for text in hide([\"1\", \"2\"])])",
     "return string([parse(Int, character) for character in \"1409\"], parse(UInt8, '7'), parse(Int32, text == \"\" ? '0' : '9'))",
     "return string(parse(Int, 'Z'))", "return string(parse(Int, 'é'))", "return string(parse(Bool, '2'))",
     "return string(parse(hide(Char), \"a\"))", "return string(parse(hide(String), \"a\"))", "return string(parse(hide(3), \"a\"))"]]

"A text with the first line of a `MethodError`. Some versions of Julia write `Core.TypeEgal{Int64}` for the type of the value `Int`."
forget_known_parts(text) = replace(replace(text, r"(MethodError: [^\n]*)\n.*"s => s"\1"), "Core.TypeEgal{" => "Type{")

@testset "parse and tryparse select the method of the type in the run as stock Julia does" begin
    @test compare_bodies(string(CALL_LIBRARY, "\n", read_library_group("parse.gl")), OPEN_NUMBER_TYPES, OPEN_NUMBER_BODIES; forget = forget_known_parts) == []
end
