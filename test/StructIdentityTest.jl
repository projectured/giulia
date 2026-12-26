# `===` of two structs that can not change with a field of an open type: the code compares the fields of exact types, and the run process those of open types. Each call is compared
# with stock Julia. A struct as the key of a set or of a dictionary needs it, also with an `isequal` and a `hash` of its own.

load_helpers("CallComparison", "LanguageComparison", "LanguageRun", "LanguageText")

const KEY_LIBRARY = string(join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n"), "\n")

const KEY_TYPES = """
    abstract type Paint end
    struct Red <: Paint
        level::Int
    end
    struct Mix <: Paint
        first::Paint
        second::Union{Nothing,Paint}
    end
    mutable struct Pot <: Paint
        level::Int
    end
    struct PaintKey
        text::String
        paint::Paint
    end
    struct Opt
        value::Union{Nothing,Int}
    end
    struct Note
        value::Any
        count::Int
    end
    struct Row
        cells::Tuple{Any,Int}
        name::Symbol
    end
    struct Size
        parts::@NamedTuple{width::Any, height::Int}
    end
    struct Frame
        key::PaintKey
        opt::Opt
    end
    struct Crate{T}
        value::T
        note::Any
    end
    struct Word
        text::String
        mark::Any
    end
    function Base.isequal(a::Word, b::Word)::Bool
        return a.text == b.text
    end
    function Base.hash(word::Word, seed::UInt64)::UInt64
        return hash(word.text, seed)
    end
    @noinline function hide(value::Any)::Any
        return value
    end
    function make_adder(count::Int)
        return x -> x + count
    end
    """

# The values of each struct. Two of them are the same when their texts say it.
const KEY_VALUES = [
    "PaintKey" => ["PaintKey(\"a\", Red(1))", "PaintKey(\"a\", Red(2))", "PaintKey(\"b\", Red(1))", "PaintKey(\"a\", Mix(Red(1), nothing))", "PaintKey(\"a\", Mix(Red(1), Mix(Red(2), Red(1))))",
                   "PaintKey(\"a\", Mix(Red(1), Mix(Red(2), Red(3))))"],
    "Opt" => ["Opt(1)", "Opt(2)", "Opt(nothing)"],
    "Note" => ["Note(1, 1)", "Note(1, 2)", "Note(1.0, 1)", "Note(0.0, 1)", "Note(-0.0, 1)", "Note(NaN, 1)", "Note(true, 1)", "Note('a', 1)", "Note(\"a\", 1)", "Note(:a, 1)", "Note(nothing, 1)", "Note(Int, 1)",
               "Note((1, \"a\"), 1)", "Note((1.0, \"a\"), 1)", "Note((a = 1,), 1)", "Note((b = 1,), 1)", "Note(Note(1, 1), 1)", "Note(Opt(nothing), 1)", "Note(hide, 1)", "Note(make_adder(1), 1)",
               "Note(make_adder(2), 1)"],
    "Row" => ["Row((1, 1), :a)", "Row((\"b\", 1), :a)", "Row((Red(1), 1), :a)", "Row((Red(1), 1), :b)"],
    "Size" => ["Size((width = 1, height = 1))", "Size((width = 1.0, height = 1))", "Size((width = nothing, height = 1))"],
    "Frame" => ["Frame(PaintKey(\"a\", Red(1)), Opt(1))", "Frame(PaintKey(\"a\", Red(1)), Opt(nothing))", "Frame(PaintKey(\"a\", Red(2)), Opt(1))"],
    "Crate{Int}" => ["Crate{Int}(1, nothing)", "Crate{Int}(1, Red(1))", "Crate{Int}(2, Red(1))"],
    "Word" => ["Word(\"a\", 1)", "Word(\"a\", 2)", "Word(\"b\", 1)"]]

make_name(type) = replace(type, r"\W" => "_")

"A function that compares two values of a type in each way: with known types, with one type or no type that the compiler knows, and as parts of a tuple."
make_comparison(type) = """
    function compare_$(make_name(type))(a::$type, b::$type)::String
        return string(a === b, " ", a !== b, " ", a == b, " ", isequal(a, b), " ", objectid(a) == objectid(b), " ", hash(a) == hash(b), " ", hide(a) === b, " ", a === hide(b), " ",
                      hide(a) === hide(b), " ", (a, 1) === (b, 1), " ", (1, a) === (1, hide(b)), " ", a === nothing, " ", a === 1)
    end
    """

@testset "`===` compares two structs with a field of an open type" begin
    calls = ["compare_$(make_name(type))($a, $b)" for (type, values) in KEY_VALUES for a in values for b in values]
    @test find_call_differences(KEY_TYPES * join(make_comparison(first(pair)) for pair in KEY_VALUES), calls) == []
end

@testset "an object in a field of an open type is the same one only by its place" begin
    objects = """
        function make_object(is_array::Bool)::Any
            if is_array
                return [1]
            end
            return Pot(1)
        end
        function compare_objects(is_shared::Bool, is_array::Bool)::String
            object = make_object(is_array)
            a = Note(object, 1)
            b = Note(make_object(is_array), 1)
            if is_shared
                b = Note(object, 1)
            end
            return string(a === b, " ", Note(a, 1) === Note(b, 1), " ", a == b)
        end
        function compare_long_chains(count::Int, last::Int)::Bool
            a = Note(0, 1)
            b = Note(last, 1)
            for index in 1:count
                a = Note(a, index)
                b = Note(b, index)
            end
            return a === b
        end
        """
    calls = [["compare_objects($is_shared, $is_array)" for is_shared in (true, false) for is_array in (true, false)]; ["string(compare_long_chains(1000, $last))" for last in (0, 1)]]
    @test find_call_differences(KEY_TYPES * objects, calls) == []
end

@testset "a struct with a field of an open type is a key" begin
    uses = """
        function use_keys(keys::Vector{K})::String where {K}
            set = Set{K}()
            same = IdSet{K}()
            table = Dict{K,Int}()
            for round in 1:2
                for index in 1:length(keys)
                    push!(set, keys[index])
                    push!(same, keys[index])
                    table[keys[index]] = get(table, keys[index], 0) + index
                end
            end
            total = 0
            for key in keys
                total = total * 7 + table[key]
            end
            delete!(table, keys[1])
            return string(length(set), " ", length(same), " ", length(table), " ", total, " ", keys[1] in set, " ", haskey(table, keys[1]), " ", haskey(table, keys[2]), " ", keys[2] in keys)
        end
        """
    calls = ["use_keys($type[$(join([values; values[1:2]], ", "))])" for (type, values) in KEY_VALUES]
    text, runs = make_call_program(KEY_TYPES * uses, calls)
    program = compile_program(KEY_LIBRARY * text)
    @test [calls[place] for (place, result) in enumerate(run_calls(program, runs)) if result.outcome != Giulia.passed || result.text in ("no method", "another")] == []
    @test find_differences(program, text, runs) == []
end
