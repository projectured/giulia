# Pairs: `a => b` calls the method of the library, `a, b = pair`, `for (a, b) in pairs` and `(pair..., c)` take the two values, and the functions and the print of a pair give what those of
# stock Julia give. The program for stock Julia does not have the group of the library, so it uses the `Pair` of Julia.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const PAIR_LIBRARY = string(join(map(read_library_group, ["pair.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl"]), "\n"), "\n", TEXT_FUNCTIONS)

"The setting that makes the run process search the memory at each new value, and check each search."
const SEARCH_AT_EACH_VALUE = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")

const PAIR_PROGRAM = """
    const DEPTH = ScopedValue(1)
    struct Place
        x::Int
        name::String
    end
    mutable struct Holder
        pair::Pair{String,Place}
        other::Union{Nothing,Pair{Int,Int}}
        open::Any
    end
    function get_depth()::Int
        return DEPTH[]
    end
    function run_values(text::String)
        pair = text => 3
        nested = 1 => 2 => 3
        make = (=>)
        parts = String[]
        push!(parts, string(pair.first, pair.second, nested.first, nested.second.second, make('a', 2.5).second))
        push!(parts, string(pair isa Pair{String,Int}, pair isa Pair, pair isa Pair{String}, pair isa Pair{Int,Int}, typeof(pair), typeof(nested), typeof(text => nothing)))
        push!(parts, string(with(get_depth, DEPTH => 5), (1 + 2 => 3 * 4).second, (1 < 2 => text == "").first))
        name, count = pair
        second, third = 2 => 3
        push!(parts, string(name, count, second, third))
        total = 0
        for (key, value) in [1 => 2.5, 2 => 4.5]
            total = total + key * Int(value * 2)
        end
        for (key, _) in [1 => "a", 2 => "b"]
            total = total + key
        end
        for part in (2 => 5)
            total = total * 3 + part
        end
        push!(parts, string(total))
        for part in pair
            push!(parts, string(part))
        end
        holder = Holder(text => Place(1, text), nothing, text => nested)
        place, holder.other = holder.pair, 4 => 5
        push!(parts, string(place.second.name, holder.other.second, holder.pair.second.x, holder.open.second.first))
        return join_texts(parts, "; ")
    end
    # Only the run knows the types of these pairs.
    function run_open_values(text::String)
        total = 0
        values = Any[1 => 2, (3, 4), [5, 6], 7 => 8]
        for (key, value) in values
            total = total * 3 + key * value
        end
        for part in values[4]
            total = total * 3 + part
        end
        pairs = Pair[text => 'b', 1 => 2.5, nothing => [1], (1, text) => Place(2, text)]
        name, letter = pairs[1]
        one, half = pairs[2]
        none, items = pairs[3]
        tuple, place = pairs[4]
        open = Any[values[1], 1.5]
        joined = open[1] => open[2]
        return string(total, name, letter, one, half, none === nothing, items[1], tuple[2], place.name, joined.second, joined.first.second, joined isa Pair{Pair{Int,Int},Float64})
    end
    function get_second(pair::Union{Nothing,Pair{Int,String}})::String
        if pair === nothing
            return "none"
        end
        number, name = pair
        return string(name, number)
    end
    function run_union(text::String)
        return string(get_second(nothing), get_second(3 => text))
    end
    function add_last(items::T, last) where {T}
        return (items..., last)
    end
    # The two values of a pair are parts of the tuple, also when only the run knows the pair.
    function run_splats(text::String)
        pair = text => 3
        place = Place(1, text) => (2, text)
        holder = Holder(text => Place(4, text), 5 => 6, nothing => (size = 7, name = text))
        parts = [string((pair..., 1)), string((0, pair..., pair...)), string((place..., 'c')[1].name, (place..., 'c')[2]), string((pair...,) === (text, 3), typeof((pair..., 1)) === Tuple{String,Int,Int})]
        push!(parts, string((holder.pair..., 1)[2].name, (holder.open..., holder.other..., 2)))
        values = Any[pair, 1 => 2.5, nothing => [1], (1, 2) => 3, :a => (1 => 2), 'b' => (size = 1,), Pair{Any,Any}((1, text), 2)]
        for value in values
            push!(parts, string((value..., 1), (0, value..., value...), add_last(value, 9)))
        end
        push!(parts, string(add_last(pair, 9), add_last(Pair{Any,Any}(1, text), 2), ([1 => 2, 3 => 4]..., 5)))
        return join_texts(parts, "; ")
    end
    # A pair has two places, also when only the run knows the pair.
    function run_places(text::String)
        pair = text => 3
        parts = [string(length(pair), firstindex(pair), lastindex(pair), pair[end], pair[end - 1], reverse(pair), reverse(pair) isa Pair{Int,String})]
        for value in Any[pair, 1 => 2.5, nothing => [1]]
            push!(parts, string(length(value), firstindex(value), lastindex(value), value[end], reverse(value)))
        end
        return join_texts(parts, "; ")
    end
    struct LimitHolder
        pair::Pair{<:Integer,Int}
    end
    function hold_first(pair::Pair{<:Integer,Int})
        one, other = pair
        return map(step -> one + step, (1, other))
    end
    function join_parts(pair::Pair{<:Union{Int,String},Int})::String
        one, other = pair
        return string(one, other)
    end
    function read_last(pair::Pair{<:Integer,<:AbstractVector})
        count, items = pair
        return string(count, length(items), items[2])
    end
    function add_pairs(pairs::Vector{<:Pair{<:Integer,Int}})
        total = 0
        for (key, value) in pairs
            total = total * 3 + key * value
        end
        return total
    end
    function add_parts(pair::Pair{Int,<:Integer})
        total = 0
        for part in pair
            total = total * 3 + part
        end
        return total
    end
    # A limit in the braces of a pair leaves the type of this part to the run.
    function run_limits(text::String)
        holder = LimitHolder(5 => 6)
        one, other = holder.pair
        return string(hold_first(1 => 2), hold_first(true => 3), join_parts(4 => 5), join_parts(text => 5), read_last(2 => [1, 7]), read_last(3 => [text, "b", "c"]), add_pairs([1 => 2, 3 => 4]),
            add_parts(7 => 8), one + other, string(holder.pair), holder.pair isa Pair{<:Integer,Int})
    end
    function run_too_many(text::String)
        a, b, c = Any[1 => 2][1]
        return string(a, b, c)
    end

    function call_with(with, IOContext)::String
        return string(with(1 => 2, 3 => 4), IOContext(1 => 2))
    end
    # A variable can have the name `with` or `IOContext`, and a pair in the call of its value is a value.
    function run_variables(text::String)
        return string(call_with((one, other) -> (other.second, one.first), pair -> (pair, text)), call_with((one, other) -> one => other, pair -> pair.second))
    end

    function describe_order(one, other)
        return string(one == other, " ", isequal(one, other), " ", hash(one) == hash(other), " ", isless(one, other), " ", isless(other, one))
    end
    function run_comparisons(text::String)
        not_number = 0.0 / 0.0
        parts = [describe_order(1 => 2, 1.0 => 2.0), describe_order(1 => 2, 1 => 3), describe_order(1 => not_number, 1 => not_number), describe_order(2 => 1, 1 => 2),
            describe_order('é' => 0.0, 'é' => -0.0), describe_order((1 => 2) => 3, (1 => 2) => 3), describe_order('é' => (1 => 2), 'é' => (1 => 3)), string((text => (1, 2)) == (text => (1.0, 2.0)))]
        sorted = sort!([2 => 'b', 1 => 'c', 2 => 'a', 1 => 'b'])
        push!(parts, string(sorted, Any[1 => 2] == Any[1.0 => 2], (1 => 2) in [1 => 3, 1 => 2], hash([1 => 2]) == hash([1 => 2])))
        return join_texts(parts, "; ")
    end

    function run_prints(text::String)
        parts = [string(1 => 2), string(text => 'b'), string(1 => 2 => 3), string((1 => 2) => 3), string(1 => nothing), string(Pair{Any,Any}(1, 2)), string(Pair{Any,Int}(1, 2)),
            string(UInt8(1) => 2.0f0), string(Any[1] => Int[]), string(:a => (1, true)), string(Pair{Any,Any}((1, 2), 2 => 3)), string(Pair{Int,Union{Nothing,Bool}}(1, true))]
        push!(parts, string([1 => 2, 3 => 4], Any[1 => 2, 3 => 4.0], [UInt8(1) => 2.0f0], [Pair{Any,Int}(1, 2)], [1 => true], [1 => [2]], (1 => 2, 3), [(1 => 2) => 3]))
        push!(parts, string([Pair{Int,Union{Nothing,Bool}}(1, true), Pair{Int,Union{Nothing,Bool}}(2, nothing)], [Pair{Int,Union{Nothing,Float32}}(1, 2.5f0)], [1 => Pair{Any,Any}(1, 2)], Pair[1 => 2, "a" => 'b']))
        push!(parts, repr(1 => 2; context = IOContext(IOBuffer(), :compact => true)))
        push!(parts, repr([1 => true]; context = IOContext(IOBuffer(), :typeinfo => Vector{Pair{Int,Bool}})))
        push!(parts, string(typeof([1 => 2]), " ", Pair{Int,String}[]))
        return join_texts(parts, "; ")
    end

    function ask_kind(items::Vector{T})::String where {T}
        return string(isconcretetype(T), " ", isabstracttype(T), " ", isstructtype(T), " ", ismutabletype(T))
    end
    # A type parameter can be a union, which is no value of the language.
    function run_questions(text::String)
        lists = Any[Int[], Union{Nothing,Int}[], Any[], Place[], Union{Int,String}[], Holder[]]
        parts = [ask_kind(Int[]), ask_kind(Union{Nothing,Int}[]), ask_kind(Any[]), ask_kind(Place[]), ask_kind(Union{Int,String}[]), ask_kind(Holder[])]
        for items in lists
            push!(parts, ask_kind(items))
        end
        return join_texts(parts, "; ")
    end
    """

const PAIR_CALLS = [name => text for name in ("run_values", "run_open_values", "run_union", "run_splats", "run_places", "run_limits", "run_too_many", "run_variables", "run_comparisons", "run_prints", "run_questions") for text in ("", "héllo")]

"The program of the pairs for stock Julia, which has the type `ScopedValue` in a module."
const JULIA_PAIR_PROGRAM = TEXT_FUNCTIONS * PAIR_PROGRAM

@testset "pairs give what those of stock Julia give" begin
    for is_direct in (false, true)
        program = compile_program(PAIR_LIBRARY * PAIR_PROGRAM; is_direct)
        @test find_differences(program, JULIA_PAIR_PROGRAM, PAIR_CALLS) == []
        withenv(() -> (@test find_differences(program, JULIA_PAIR_PROGRAM, PAIR_CALLS) == []), SEARCH_AT_EACH_VALUE...)
    end
end

const KEY_PROGRAM = """
    function keep_open(value::Any)::Any
        return value
    end
    function run_known(text::String)
        return string(Base.get(IOContext(IOBuffer(), keep_open(:limit => true)), :limit, false))
    end
    function run_open(text::String)
        return string(Base.get(IOContext(keep_open(IOBuffer()), keep_open(text => 5)), :limit, false))
    end
    function run_wrong(text::String)
        try
            return string(Base.get(IOContext(keep_open(text), keep_open(:limit => true)), :limit, false))
        catch exception
            output = IOBuffer()
            showerror(output, exception)
            return String(Base.take!(output))
        end
    end
    """

@testset "an `IOContext` stops for a pair that only the run knows" begin
    message = "the keys of an `IOContext` need the sign `=>` in its brackets, as in `IOContext(io, :limit => true)`, and this pair is a value"
    for is_direct in (false, true)
        results = run_calls(compile_program(PAIR_LIBRARY * KEY_PROGRAM; is_direct), ["run_known" => "", "run_open" => "a", "run_wrong" => "a"])
        @test [result.text for result in results] == [message, message, "MethodError: no method matching IOContext(::String, ::Pair{Symbol, Bool})"]
    end
end

@testset "a wrong use of a pair says what the program can write" begin
    find_first_errors(body; library = PAIR_LIBRARY) = unique(last.(find_errors(ask_about("$library\nfunction run(text::String)\n $body\nend\n"))))
    for (body, message) in ("a, b, c = 1 => 2\n return a" => "=>(Any, Any) where {Int, Int} gives Pair{Int,Int}, which has fewer than 3 parts",
                            "for (a, b, c) in [1 => 2]\n end\n return 1" => "each pass of the loop gives Pair{Int,Int}, which has fewer than 3 parts",
                            "a, b = Ref(1)\n return a" => "there is no function or struct Ref")
        @test find_first_errors(body) == [message]
    end
    message = "there is no method =>(Int, Int); `a => b` needs a method of the program, such as `function Base.:(=>)(first::A, second::B) where {A, B}`, which the library has"
    @test find_first_errors("return string(1 => 2)"; library = TEXT_FUNCTIONS) == [message]
end
