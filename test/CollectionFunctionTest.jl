# The functions of the library that take values of any type or whole collections: `join`, `lpad` and `summary` of any value, `split` with a text, `issubset`, `allunique`, `checkbounds`, `Dict(a => b, c => d)`,
# `isapprox`, `isinteger` and `isidentifier`. Each function gets random calls with known and with open types, and stock Julia runs the same program with its own functions.

load_helpers("SmallFunctionUse")

const COLLECTION_PROGRAM = """
    function make_float(number::Int)::Float64
        number == 9 && return NaN
        number == 8 && return -0.0
        number == 7 && return 0.0
        return number / 4
    end
    function make_mixed(number::Int)::Any
        number % 3 == 0 && return number
        number % 3 == 1 && return string("t", number)
        return make_float(number)
    end
    function describe_parts(parts::Vector{SubString{String}})::String
        texts = String[]
        for part in parts
            push!(texts, describe_part(part))
        end
        return string(length(texts), join_texts(texts, ";"))
    end
    # The keys in their order, because two dictionaries can have different orders.
    function join_pairs(pairs::Pair...)
        return Dict(pairs)
    end
    function describe_dictionary(dictionary)::String
        texts = String[]
        for number in 0:9
            if haskey(dictionary, number)
                push!(texts, string(number, "=", dictionary[number]))
            end
        end
        return string(typeof(dictionary), length(dictionary), join_texts(texts, ";"))
    end

    function use_collections(given::Vector{SubString{String}})::Vector{String}
        numbers = Int[]
        others = Int[]
        for value in split(String(given[1]), ' ')
            ncodeunits(value) == 0 || push!(numbers, read_number(value))
        end
        for value in split(String(given[2]), ' ')
            ncodeunits(value) == 0 || push!(others, read_number(value))
        end
        place = read_number(given[3])
        key = read_number(given[4])
        mark = String(given[5])
        floats = Float64[]
        mixed = Any[]
        symbols = Symbol[]
        for number in numbers
            push!(floats, make_float(number))
            push!(mixed, make_mixed(number))
            push!(symbols, Symbol(string("s", number)))
        end
        texts = String[]
        for call in [() -> checkbounds(numbers, place), () -> checkbounds(Bool, numbers, place), () -> checkbounds(numbers, others), () -> checkbounds(Bool, floats, others), () -> checkbounds(Bool, open_value(mixed), open_value(place)),
                     () -> checkbounds(Bool, 1:place, 1:3), () -> checkbounds(mixed, 1:place),
                     () -> issubset(others, numbers), () -> issubset(others, Set(numbers)), () -> issubset(Set(others), numbers), () -> issubset(Set(others), Set(numbers)), () -> issubset((others...,), numbers), () -> issubset(others, (numbers...,)),
                     () -> issubset(others, 1:place), () -> issubset(1:place, numbers), () -> issubset(open_value(others), open_value(numbers)), () -> issubset(open_value(others), open_value(Set(numbers))), () -> issubset(floats, floats),
                     () -> issubset(Set(floats), floats), () -> issubset(floats, vcat(floats, zeros(80))), () -> issubset(others, floats),
                     () -> allunique(numbers), () -> allunique(others), () -> allunique(floats), () -> allunique(mixed), () -> allunique((others...,)), () -> allunique(open_value(numbers)), () -> allunique(symbols), () -> allunique(1:place),
                     () -> allunique(Set(numbers)), () -> allunique(string(place, key)),
                     () -> describe_dictionary(Dict(place => key, key => place)), () -> describe_dictionary(Dict(place => mark, key => "b", 3 => "c")), () -> describe_dictionary(Dict(1 => mark, 2 => mark, place => "x", key => "y", 5 => "z")),
                     () -> describe_dictionary(Dict{Int,Any}(place => mark, key => 2)), () -> describe_dictionary(Dict{Int,Any}(place => mark, key => 2, 3 => 1.5)), () -> describe_dictionary(Dict{Int,Float64}(place => 1, key => 2.5)),
                     () -> describe_dictionary(Dict{Any,Any}(place => nothing, key => 'a', 3 => 4, 4 => mark)),
                     () -> describe_dictionary(Dict((place => mark, key => "b", 3 => "c"))), () -> describe_dictionary(join_pairs(place => key)), () -> describe_dictionary(join_pairs()), () -> describe_dictionary(join_pairs(place => mark, key => "b", place => "c")),
                     () -> join(numbers), () -> join(numbers, ", "), () -> join(numbers, ','), () -> join(numbers, mark, " and "), () -> join(floats, mark), () -> join(mixed, ", "), () -> join(mixed, ", ", mark), () -> join(symbols, mark),
                     () -> join((numbers...,), mark), () -> join((place, mark, 'a', nothing), "; "), () -> join(1:place, ' '), () -> join(open_value(mixed), open_value(mark)), () -> join(open_value(symbols), "-", '+'), () -> join(numbers, place),
                     () -> join(Set([place]), ","), () -> join(mark, "."), () -> join(open_value(mark), '-'), () -> join(split(mark, ' '), key), () -> join([mark, "b"], 1, 2),
                     () -> lpad(place, key), () -> rpad(place, key), () -> lpad(place, key, '0'), () -> rpad(place, key, "ab"), () -> lpad(make_float(key), 7, 'y'), () -> rpad(1.5, key, mark),
                     () -> lpad(open_value(place), open_value(key)), () -> rpad(open_value(mark), key, open_value('.')), () -> rpad(Symbol("s"), key), () -> lpad(nothing, 9, '_'), () -> lpad('é', key), () -> rpad(open_value(place), key, "é"),
                     () -> summary(numbers), () -> summary(floats), () -> summary(open_value(mixed)), () -> summary(symbols), () -> summary(1:place), () -> summary(1:2:place), () -> summary(Set(numbers)), () -> summary(open_value(Dict(place => key))),
                     () -> summary(Dict(place => key, key => key)), () -> summary(keys(Dict(place => key, key => key))), () -> summary(open_value(values(Dict(place => mark)))), () -> summary(mark), () -> summary(open_value(mark)),
                     () -> summary(SubString(string("ab", mark), 1, 2)), () -> summary(place), () -> summary(open_value(1.5)), () -> summary('a'), () -> summary(nothing), () -> summary(:a), () -> summary((place, mark)), () -> summary((a = 1, b = mark)),
                     () -> summary(Int), () -> summary(place => mark), () -> sprint(summary, numbers), () -> sprint(summary, open_value(mark)), () -> summary([numbers, others]), () -> string(sprint(io -> summary(io, place)), summary(Any[]))]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_collections(text::String)
        return join_calls(use_collections, text)
    end

    function is_mark(character::Char)::Bool
        return character == ',' || character == ' ' || character == 'é'
    end
    function split_texts(values::Vector{SubString{String}})::Vector{String}
        text = String(values[1])
        wanted = values[2]
        separator = String(wanted)
        limit = read_number(values[3])
        texts = String[]
        for call in [() -> split(text, separator), () -> split(text, wanted), () -> split(text, separator; limit = limit), () -> split(text, separator; keepempty = false), () -> split(text, separator; limit = limit, keepempty = false),
                     () -> split(values[1], wanted), () -> split(values[1], separator; limit = 2), () -> split(text, text), () -> split(text, ""), () -> split(text, ""; limit = limit), () -> split(text, ", "),
                     () -> split(text), () -> split(values[1]), () -> split(text; limit = limit), () -> split(text; keepempty = true), () -> split(text; limit = limit, keepempty = true),
                     () -> split(text, is_mark), () -> split(text, is_mark; limit = limit), () -> split(text, isspace; keepempty = false), () -> split(values[1], character -> character == 'a'; limit = limit, keepempty = false),
                     () -> split(open_value(text), open_value(separator))::Vector{SubString{String}}, () -> split(open_value(values[1]))::Vector{SubString{String}}, () -> split(open_value(text), open_value(','))::Vector{SubString{String}}]
            push!(texts, try_call(() -> describe_parts(call())))
        end
        return texts
    end
    function run_splits(text::String)
        return join_calls(split_texts, text)
    end

    function compare_floats(values::Vector{SubString{String}})::Vector{String}
        a = reinterpret(Float64, read_number(values[1]))
        b = reinterpret(Float64, read_number(values[2]))
        limit = reinterpret(Float64, read_number(values[3]))
        number = read_number(values[4])
        other = read_number(values[5])
        texts = String[]
        for call in [() -> isapprox(a, b), () -> isapprox(a, b; atol = limit), () -> isapprox(a, b; rtol = limit), () -> isapprox(a, b; atol = limit, rtol = 0.25), () -> isapprox(a, b; nans = true), () -> isapprox(a, b; atol = 1),
                     () -> isapprox(a, b; atol = 0), () -> isapprox(a, b; rtol = 1), () -> isapprox(number, b), () -> isapprox(a, number; atol = limit), () -> isapprox(number, Float64(number)), () -> isapprox(Float64(number), other),
                     () -> isapprox(Float32(a), b), () -> isapprox(a, Float32(b)), () -> isapprox(Float32(a), a), () -> isapprox(Float32(a), b; atol = limit), () -> isapprox(a, Float32(b); rtol = limit, nans = true),
                     () -> isapprox(number, other), () -> isapprox(number, other; atol = 3), () -> isapprox(number, other; atol = other), () -> isapprox(open_value(a), open_value(b)), () -> isapprox(open_value(number), open_value(b); atol = open_value(limit)),
                     () -> isinteger(a), () -> isinteger(limit), () -> isinteger(number), () -> isinteger(open_value(a)), () -> isinteger(Float64(number)), () -> isinteger(Float32(number) / 2), () -> isinteger(open_value(Float32(b)))]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_floats(text::String)
        return join_calls(compare_floats, text)
    end
    """

draw_list(random, limit) = join(rand(random, 0:9, rand(random, 0:limit)), " ")
function draw_collection_call(random)
    numbers = draw_list(random, 8)
    others = isempty(numbers) || rand(random) < 0.5 ? draw_list(random, 3) : join(rand(random, split(numbers), rand(random, 0:3)), " ")
    return (numbers, others, rand(random, -1:9), rand(random, 0:9), rand(random, ["", "a", "é, ", "日 b", "😀"]))
end

draw_split_call(random) = (text = draw_small_text(random, 9); (text, draw_wanted(random, text), rand(random, -1:5)))

const HARD_FLOATS = [0.0, -0.0, 1.0, -1.0, 2.5, 1.0e-9, Inf, -Inf, NaN, floatmax(Float64), -floatmax(Float64), nextfloat(0.0), 1.0e17, 0.5]
draw_hard_float(random) = rand(random) < 0.6 ? rand(random, HARD_FLOATS) : randn(random) * 10.0^rand(random, -9:18)
"Two floats that are nearly equal in most cases, and a limit near their distance."
function draw_float_call(random)
    a = draw_hard_float(random)
    b = rand(random) < 0.3 ? draw_hard_float(random) : a * (1 + randn(random) * 10.0^rand(random, -17:0))
    limit = rand(random) < 0.3 ? draw_hard_float(random) : abs(a - b) * rand(random, [0.5, 1.0, 1.5])
    number = rand(random, [typemax(Int), typemin(Int), 0, 1, -5, 2^53 + 1, rand(random, -9:9), rand(random, Int)])
    other = rand(random) < 0.5 ? number + rand(random, -4:4) : rand(random, [typemax(Int), typemin(Int), 7])
    return (reinterpret.(Int, (a, b, limit))..., number, other)
end

@testset "the functions for values of any type give the results of stock Julia" begin
    random = MersenneTwister(1)
    draws = ["run_collections" => draw_collection_call, "run_splits" => draw_split_call, "run_floats" => draw_float_call]
    calls = [name => text for (name, draw) in draws for text in make_call_texts(draw, random)]
    for is_direct in (false, true)
        @test compare_small_program(COLLECTION_PROGRAM, calls; is_direct) == Dict()
    end
end

const NAME_PROGRAM = """
    # For each code point, 0 for a character that a name can not have, 1 for one that it can start with, and 2 for one that it can have only behind its first one.
    function run_characters(text::String)::String
        kinds = UInt8[]
        for code in 0:1114111
            character = string(Char(code))
            kind = 48
            if isidentifier(character)
                kind = 49
            elseif isidentifier(string("a", character))
                kind = 50
            end
            push!(kinds, UInt8(kind))
        end
        return String(copy(kinds))
    end
    function run_names(text::String)::String
        lines = String[]
        for name in split(text, '\\n')
            push!(lines, string(isidentifier(name), isidentifier(String(name)), isidentifier(Symbol(name))))
        end
        return join_texts(lines, "\\n")
    end
    """

@testset "`isidentifier` knows each character of stock Julia" begin
    names = ["", "a", "a1", "1a", "a!", "!a", "true", "false", "trues", "nothing", "end", "αβ", "a b", "x′", "∑", "é", "e\u301", "\u301", "a\xff", "\xc3", "_", "a.b", "日本", "😀"]
    characters, listed = run_calls(compile_program(string(SMALL_LIBRARY, TEXT_FUNCTIONS, NAME_PROGRAM)), ["run_characters" => "", "run_names" => join(names, "\n")]; time_limit = 60.0)
    describe_character(text) = Base.isidentifier(text) ? '1' : Base.isidentifier("a" * text) ? '2' : '0'
    @test characters.text == join(describe_character(string(Char(code))) for code in 0:0x10ffff)
    @test listed.text == join((string(Base.isidentifier(name))^3 for name in names), "\n")
end

@testset "a program writes its own `summary`, and a function has none" begin
    program = """
        struct Mark
            name::String
        end
        function summary(io::IO, mark::Mark)::Nothing
            print(io, "the mark ", mark.name)
            return nothing
        end
        function hide(value)::Any
            return value
        end
        function run_summary(text::String)::String
            return string(summary(Mark("a")), "; ", summary(hide(Mark("b"))), "; ", sprint(summary, hide(Mark("c"))), "; ", summary([Mark("d")]))
        end
        function run_function(text::String)::String
            return summary(hide(isodd))
        end
        """
    answer, refused = run_calls(compile_program(string(SMALL_LIBRARY, program)), ["run_summary" => "", "run_function" => ""])
    @test answer.text == "the mark a; the mark b; the mark c; 1-element Vector{Mark}"
    # Julia writes the count of the methods of a function, which a program in Giulia can not ask for.
    @test contains(refused.text, "Giulia has no `summary` of a function")
end
