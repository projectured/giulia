# The exceptions of `Dict`, `IdDict`, `Set` and `IdSet`, the calls that an edit refuses, the prints that have no equal text in Julia, and the constructors of a program for these types.

load_helpers("DictionaryPrograms")

const THROWN = [
    "set refuses a number" => "push!(Set{Int}(), 1.5)\n return 1", "set pop of an unknown key" => "pop!(Set([1]), 5)\n return 1", "set pop of an empty set" => "pop!(Set{Int}())\n return 1",
    "dict unknown key" => "return Dict{String,Int}()[text]", "dict pop of an unknown key" => "pop!(Dict([1 => 2]), 5)\n return 1", "dict pop of an empty one" => "pop!(Dict{Int,Int}())\n return 1",
    "a value of another type" => "d = Dict{Int,String}()\n d[1] = Any[5][1]\n return 1", "a key of another type" => "d = Dict{Int,String}()\n d[Any[text][1]] = text\n return 1",
    "a value of another type for a tuple" => "d = Dict{Tuple{String,Int},Int}()\n d[(\"a\", 14)] = hide(\"x\")\n return 1",
    "identity set refuses a number" => "push!(IdSet{Float64}(), 1)\n return 1", "identity dict refuses a number" => "d = IdDict{Float64,Int}()\n d[1] = 2\n return 1"]

@testset "a call throws where that of stock Julia throws" begin
    text = make_use_program(last.(THROWN))
    calls = ["use_$place" => "" for place in eachindex(THROWN)]
    program = compile_program(DICTIONARY_LIBRARY * text)
    program_module = define_in_julia(TEXT_FUNCTIONS * text)
    # The messages about a wrong type have another text in Julia, so only the types of the exceptions are compared.
    for ((name, _), call, result) in zip(THROWN, calls, run_calls(program, calls))
        @test (name, result.outcome, result.exception) == (name, Giulia.stopped, run_in_julia(program_module, call...)[3])
    end
end

# These texts have the order of the program, or they show a type or a message that Julia writes in another way.
@testset "the prints that have no equal text in Julia" begin
    bodies = ["d = Dict{Int,Int}()\n for number in 1:12\n d[13 - number] = number\n end\n delete!(d, 11)\n return repr(d; context = IOContext(IOBuffer(), :limit => true))" =>
                  "Dict(12 => 1, 10 => 3, 9 => 4, 8 => 5, 7 => 6, 6 => 7, 5 => 8, 4 => 9, 3 => 10, 2 => 11…)",
              "return string(IdSet{Int}([2, 1]), IdSet{Any}(), IdDict{Any,Any}([2 => 1]), IdDict{Int,Int}())" => "IdSet{Int64}([2, 1])IdSet{Any}()IdDict{Any, Any}(2 => 1)IdDict{Int64, Int64}()",
              "try\n return string(Dict([\"a\" => 1])[\"b\"])\n catch exception\n return string(sprint(showerror, exception), \" \", exception)\n end" => "KeyError: key \"b\" not found KeyError(\"b\")",
              "d = Dict([1 => 2])\n try\n for (key, value) in d\n d[key + 1] = value\n end\n catch exception\n return sprint(showerror, exception)\n end\n return text" =>
                  "a loop can not go on after a new key in its set or its dictionary; collect the keys first, or put the new keys in after the loop"]
    program = compile_program(DICTIONARY_LIBRARY * make_use_program(first.(bodies)))
    @test [result.text for result in run_calls(program, ["use_$place" => "" for place in eachindex(bodies)])] == last.(bodies)
end

# With one hash for all keys, each search looks at each key. So 2,000 keys need 2 million comparisons, and a search that starts again at each key needs some thousand times as many.
@testset "2,000 keys with one hash" begin
    text = """
        struct Slow
            x::Int
        end
        function Base.hash(value::Slow, seed::UInt64)::UInt64
            return seed
        end
        function run(text::String)
            d = Dict{Slow,Int}()
            for number in 1:2000
                d[Slow(number)] = number
            end
            total = 0
            for number in 1:2000
                total = total + d[Slow(number)]
            end
            for number in 1:2:2000
                delete!(d, Slow(number))
            end
            return string(total, " ", length(d), " ", haskey(d, Slow(1)), " ", d[Slow(2000)])
        end
        """
    result = only(run_calls(compile_program(DICTIONARY_LIBRARY * text), ["run" => ""]; time_limit = 5.0))
    @test (result.outcome, result.text) == (Giulia.passed, "2001000 1000 false 2000")
end

# A struct of the library is a struct of the program, so a program can give it a constructor. Without such a struct, the name belongs to Julia.
@testset "a constructor of the program for a set and for a dictionary" begin
    constructors = """
        struct Basket
            items::Vector{Int}
        end
        function Set(basket::Basket)
            return Set(basket.items)
        end
        function Dict(basket::Basket, value::V) where {V}
            result = Dict{Int,V}()
            for item in basket.items
                result[item] = value
            end
            return result
        end
        """
    run_text = "function run(text::String)\n basket = Basket([1, 2, 2])\n return string(length(Set(basket)), length(Set([5])), length(Dict(basket, text)), Dict([5 => 6]))\nend\n"
    @test only(run_calls(compile_program(DICTIONARY_LIBRARY * constructors * run_text), ["run" => ""])).text == "212Dict(5 => 6)"
    for (text, slot) in ("function Set(x::Int)\n return x\nend\n" => "Set(Int)", "function eval(x::Int)\n return x\nend\n" => "eval(Int)")
        @test find_errors(ask_about(text)) == [(slot, 1, "a function can not have the name $(first(split(slot, '('))), because Julia uses it")]
    end
    own_struct = "struct Set\n x::Int\nend\nfunction Set(a::Int, b::Int)\n return Set(a + b)\nend\nfunction run(text::String)\n return string(Set(3, 4).x)\nend\n"
    @test only(run_calls(compile_program(TEXT_FUNCTIONS * own_struct), ["run" => ""])).text == "7"
end

@testset "get with a default gives the type of the values with that of the default" begin
    program = ask_about("""
        $DICTIONARY_LIBRARY
        struct Tile
            number::Int
        end
        function find_tile(tiles::Dict{Int,Tile})
            return get(tiles, 1, nothing)
        end
        function make_tile(tiles::Dict{Int,Tile})
            tile = get(tiles, 1, nothing)
            if tile === nothing
                tile = Tile(7)
            end
            return tile
        end
        function read_count(counts::Dict{String,Int})
            return get(counts, "a", 0)
        end
        function read_other(counts::Dict{String,Int})
            return get(counts, "a", "none")
        end
        function read_action(counts::Dict{String,Int})
            return get(counts, "a", x -> x)
        end
        """)
    @test find_errors(program) == []
    types = ["read_action(Dict{String,Int})" => "Any", "find_tile(Dict{Int,Tile})" => "Union{Nothing,Tile}", "make_tile(Dict{Int,Tile})" => "Tile", "read_count(Dict{String,Int})" => "Int", "read_other(Dict{String,Int})" => "Any"]
    @test [slot => string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for (slot, _) in types] == types
end

const WRONG_USE = """
    struct Loose
        x::Int
    end
    function Base.:(==)(one::Loose, other::Loose)
        return true
    end
    """

@testset "a wrong use of a dictionary says what is missing" begin
    make_wrong_program(body) = "$DICTIONARY_LIBRARY\n$USE_TYPES\n$WRONG_USE\nfunction run(text::String)\n $body\nend\n"
    for (body, message) in ("return length(Dict(5))" => "there is no Dict(Int); Dict exists as Dict(), Dict(AbstractDict), Dict(Pair), Dict(Pair, Pair, Vararg{Pair}), Dict(Pair{#1,#2}, Pair{#1,#2}, Vararg{Pair{#1,#2}}), Dict(Tuple), Dict(Vector), Dict(Vector{Pair{#1,#2}}), Dict(Vector{Tuple{#1,#2}})",
                            "return length(Set(1))" => "there is no Set(Int); Set exists as Set(), Set(AbstractSet), Set(Union{NamedTuple,Tuple}), Set(Vector)",
                            "return get(Dict([1 => 2]), 1, Val(:a))" => "a type parameter that is the type of a `Val`, as `T` of `f(x::T)`, is not in the language yet; write `x::Val` or `x` in the method",
                            "count = get(Dict([1 => 2]), 1, 0)\n count = text\n return count" => "count is Int, text gives String; write `count::Any = …` at its first value",
                            "return Dict([1 => 2]) + 1" => "`+` needs two numbers, it gets Dict{Int,Int} and Int")
        @test unique(last.(find_errors(ask_about(make_wrong_program(body))))) == [message]
    end
    # A key with an own `==` and without an own `hash` ends the run at its first use.
    for body in ("return length(Set([Loose(1)]))", "d = Dict{Loose,Int}()\n d[Loose(1)] = 2\n return 1", "return haskey(Dict{Any,Int}(), Loose(1))")
        result = only(run_calls(compile_program(make_wrong_program(body)), ["run" => ""]))
        @test (result.outcome, result.exception) == (Giulia.stopped, "MethodError")
        @test startswith(result.text, "there is no method hash(Loose, UInt64), and two equal values need one hash: ")
    end
end
