# The type of a dictionary without written types, such as `Dict(:width => 1, :title => "x")`, whose keys or values have different types. Each dictionary is compared with the one of stock
# Julia: its type, its entries and its print. Julia prints the entries in the order of their hashes, so the text of stock Julia comes from a dictionary that keeps the order of the first use.

using Random: MersenneTwister
load_helpers("LanguageComparison", "LibraryCalls")

const DICTIONARY_TYPE_GROUPS = ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]
const DICTIONARY_TYPE_LIBRARY = string(join(map(read_library_group, DICTIONARY_TYPE_GROUPS), "\n"), "\n", TEXT_FUNCTIONS)

const PAIR_TYPES = """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    struct Box{T}
        content::T
    end
    @noinline function hide(value)::Any
        return value
    end
    function pass_pairs(pairs::Pair...)
        return Dict(pairs)
    end
    """

const DESCRIBE_HERE = """
    function describe(dictionary, keys)
        return string(typeof(dictionary), " ", length(dictionary), " ", dictionary)
    end
    """

"The same function for stock Julia. The keys of `keys` say the order, and the types and the entries are those of the dictionary."
const DESCRIBE_IN_JULIA = """
    struct InOrder{K,V} <: AbstractDict{K,V}
        entries::Vector{Pair{K,V}}
    end
    Base.length(dictionary::InOrder) = length(dictionary.entries)
    Base.iterate(dictionary::InOrder, place...) = iterate(dictionary.entries, place...)
    function describe(dictionary, given)
        is_same = dictionary isa IdDict ? (===) : isequal
        entries = eltype(dictionary)[]
        for key in given
            any(entry -> is_same(entry.first, key), entries) || push!(entries, only(entry for entry in dictionary if is_same(entry.first, key)))
        end
        text = string(InOrder(entries))
        return string(typeof(dictionary), " ", length(dictionary), " ", nameof(typeof(dictionary)), text[last(findfirst("InOrder", text))+1:end])
    end
    """

const PAIR_KEYS = ["1", "2", "1.0", "2.5", "true", "UInt8(3)", "1.5f0", "text", "\"b\"", ":name", ":b", "'c'", "nothing", "Circle(1)", "Circle(2)", "Square(3)", "Box(1)", "Box(text)", "(1, 2)", "(1, text)", "(2.5,)", "Int"]
const PAIR_VALUES = [PAIR_KEYS; "[1]"; "[2.5]"; "Any[1]"; "1 => 2"; "1 => text"; "Union{Nothing,Int}[1, nothing]"]

"The forms of a call that makes a dictionary from some pairs, with the texts of their keys and values."
const DICTIONARY_FORMS = [pairs -> "Dict($(join(pairs, ", ")))", pairs -> "Dict(Any[$(join(pairs, ", "))])", pairs -> "Dict(Pair[$(join(pairs, ", "))])", pairs -> "Dict(($(join(pairs, ", ")),))",
                          pairs -> "pass_pairs($(join(pairs, ", ")))", pairs -> "Dict(Any[$(join(["($(replace(pair, " =>" => ","; count = 1)))" for pair in pairs], ", "))])",
                          pairs -> "IdDict($(join(pairs, ", ")))"]

"A function that makes a dictionary from random pairs, and describes it. A part of the values is hidden from the compiler."
function draw_dictionary_function(random, name)
    keys = rand(random, rand(random) < 0.5 ? PAIR_KEYS : rand(random, PAIR_KEYS, 3), rand(random, 1:4))
    values = rand(random, rand(random) < 0.5 ? PAIR_VALUES : rand(random, PAIR_VALUES, 2), length(keys))
    shown = [rand(random) < 0.2 ? "hide(k$index)" : "k$index" for index in eachindex(keys)]
    pairs = [startswith(value, "1 =>") ? "$key => ($value)" : "$key => $value" for (key, value) in zip(shown, values)]
    lines = join("    k$index = $key\n" for (index, key) in enumerate(keys))
    return "function $name(text::String)\n$(lines)    return describe($(rand(random, DICTIONARY_FORMS)(pairs)), Any[$(join(["k$index" for index in eachindex(keys)], ", "))])\nend\n"
end

# `DICTIONARY_CALLS=2000 julia --project test/runtests.jl DictionaryTypeTest` compares more calls.
const DICTIONARY_CALL_COUNT = parse(Int, get(ENV, "DICTIONARY_CALLS", "150"))

"The functions whose dictionary is not the one of stock Julia, with the results of both."
function find_dictionary_differences(functions)
    text = join(functions)
    program = compile_program(DICTIONARY_TYPE_LIBRARY * PAIR_TYPES * DESCRIBE_HERE * text)
    found = find_differences(program, PAIR_TYPES * DESCRIBE_IN_JULIA * text, ["run_$index" => "ab" for index in eachindex(functions)]; is_interpreted = true, time_limit = 60.0)
    return [(functions[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found]
end

@testset "a dictionary from pairs of any types is the one of stock Julia" begin
    random = MersenneTwister(1)
    @test find_dictionary_differences([draw_dictionary_function(random, "run_$index") for index in 1:DICTIONARY_CALL_COUNT]) == []
end

const SPECIAL_CALLS = ["Dict(:width => 1, :title => text)" => ":width, :title", "Dict(1 => 2, 1.5 => 3)" => "1, 1.5", "Dict(true => text, 1 => text, 1.0 => text)" => "1.0", "IdDict(true => text, 1 => text, 1.0 => text)" => "true, 1, 1.0",
                       "Dict(1 => nothing, 2 => 3)" => "1, 2", "Dict(1 => [1], 2 => Any[1])" => "1, 2", "Dict([1 => 2, 1.5 => 3])" => "1.0, 1.5", "Dict(hide([1 => 2, :a => text]))" => "1, :a",
                       # Pairs of one type give this type, and a pair of another type leaves only the types of the values.
                       "Dict(Pair{Any,Any}(1, 2), Pair{Any,Any}(3, 4))" => "1, 3", "Dict(Pair{Any,Any}(1, 2), 3 => 4)" => "1, 3", "Dict(Pair{Any,Any}[1 => 2])" => "1", "Dict(Pair[Pair{Any,Any}(1, 2)])" => "1",
                       "IdDict(Pair{Any,Any}(1, 2), 3 => 4)" => "1, 3", "IdDict(Pair{Any,Int}(1, 2), 3 => 4)" => "1, 3", "IdDict(1 => 2, 3 => text)" => "1, 3",
                       "Dict(Any[])" => "", "Dict(Pair[])" => "", "Dict(Pair{Symbol,Any}[])" => "", "Dict(())" => "", "pass_pairs()" => "", "IdDict(hide(1) => 2)" => "1",
                       # The compiler does not know that a value is a pair, or a tuple gives some of the pairs.
                       "Dict(hide(1 => 2), hide(3 => 4))" => "1, 3", "Dict(hide(1 => 2), hide(:a => text))" => "1, :a", "IdDict(hide(1 => 2), hide(3 => text))" => "1, 3",
                       "Dict((1 => 2, 3 => 4)...)" => "1, 3", "Dict(1 => 2, (3 => text, 4 => 5)...)" => "1, 3, 4",
                       "Dict(Any[[1, 2], (3, text), 4 => 5])" => "1, 3, 4", "Dict(((1, 2), (3, text)))" => "1, 3"]

@testset "a dictionary from special pairs is the one of stock Julia" begin
    functions = ["function run_$index(text::String)\n    return describe($call, Any[$keys])\nend\n" for (index, (call, keys)) in enumerate(SPECIAL_CALLS)]
    @test find_dictionary_differences(functions) == []
end

@testset "an entry that is no pair is the error of stock Julia" begin
    calls = ["Dict(Any[1, 2])", "Dict(Any[(1, 2, 3)])", "Dict(Any[(1,)])", "Dict((1 => 2, 3))", "Dict((1, 2))", "Dict(Any[1 => 2, [3]])"]
    functions = ["function run_$index(text::String)\n    try\n        return string($call)\n    catch exception\n        return sprint(showerror, exception)\n    end\nend\n" for (index, call) in enumerate(calls)]
    @test find_dictionary_differences(functions) == []
end

@testset "the compiler knows the type of a dictionary from pairs of one type" begin
    types = ["Dict(:a => 1, :b => 2)" => "Dict{Symbol,Int}", "Dict((:a => 1, :b => 2))" => "Dict{Symbol,Int}", "IdDict(:a => 1, :b => 2, :c => 3)" => "IdDict{Symbol,Int}", "Dict([1 => 2])" => "Dict{Int,Int}",
             "Dict(:a => 1, :b => text)" => "Dict", "Dict(Any[1 => 2])" => "Dict", "pass_pairs(1 => 2, 3 => 4)" => "Dict", "IdDict(:a => 1, :b => text)" => "IdDict"]
    functions = ["function make_$index(text::String)\n    return $call\nend\n" for (index, (call, _)) in enumerate(types)]
    program = ask_about(DICTIONARY_TYPE_LIBRARY * PAIR_TYPES * join(functions))
    @test find_errors(program) == []
    @test [call => string(get_answer(program, Compiler.ASK_RESULT_TYPE, "make_$index(String)")) for (index, (call, _)) in enumerate(types)] == types
end
