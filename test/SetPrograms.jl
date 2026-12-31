# The library with the sets, the random series of calls of a set, and the check of their results, for `SetLibraryTest.jl` and `SetUseTest.jl`.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const SET_LIBRARY = read_library_group("set.gl")

"The groups that the programs of this file need beside the one for sets, and the functions of the tests that stock Julia needs too."
const OTHER_TEXT = string(read_library_group("array.gl"), "\n", read_library_group("text.gl"), "\n", read_library_group("number.gl"), "\n", read_library_group("character.gl"), "\n", TEXT_FUNCTIONS)
const KNOWN_TEXT = string(SET_LIBRARY, "\n", OTHER_TEXT)

"The setting that makes the run process search the memory at each new value, and check each search."
const SEARCH_AT_EACH_VALUE = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")

"""
Random series with two sets and the keys of one pool. A pool has keys that are equal and not identical, and keys that stand in it more than one time. The number
that a series gives has each answer of each step in it.
"""
const SERIES_PROGRAM = """
    abstract type Thing end
    mutable struct Node <: Thing
        value::Int
    end
    struct Point <: Thing
        x::Int
        y::Float64
    end
    # Two amounts are equal when they differ by a number of dozens, and a set does not ask this.
    struct Amount
        value::Int
    end
    function Base.:(==)(first::Amount, second::Amount)
        return (first.value - second.value) % 12 == 0
    end
    # A struct that can not change, with an object that can.
    struct Owner
        node::Node
        name::String
    end
    mutable struct Dice
        state::Int
    end
    function draw!(dice::Dice, limit::Int)::Int
        dice.state = rem(dice.state * 1103515245 + 12345, 2147483648)
        return rem(dice.state ÷ 65536, limit)
    end

    function make_float(number::Int)::Float64
        if number == 3
            return 0.0 / 0.0
        elseif number == 4
            return -0.0
        end
        return number / 4 - 2.0
    end
    function make_thing(number::Int, nodes::Vector{Node})::Thing
        if number % 2 == 0
            return nodes[number % length(nodes) + 1]
        elseif number % 3 == 0
            return Node(number)
        end
        return Point(number % 9, make_float(number % 11))
    end
    function make_any(number::Int, nodes::Vector{Node})::Any
        kind = number % 15
        if kind == 0
            return number
        elseif kind == 1
            return make_float(number)
        elseif kind == 2
            return string(number % 40)
        elseif kind == 3
            return nothing
        elseif kind == 4
            return Amount(number)
        elseif kind == 5
            return UInt8(number % 256)
        elseif kind == 6
            return number % 2 == 0
        elseif kind == 7
            return Char(number % 300)
        elseif kind == 8
            return (nodes[number % length(nodes) + 1], number % 3)
        elseif kind == 9
            return [number]
        elseif kind == 10
            return Symbol(string("s", number % 40))
        elseif kind == 11
            return Float32(number)
        elseif kind == 12
            return Owner(nodes[number % length(nodes) + 1], string(number % 3))
        elseif kind == 13
            return () -> nodes[number % 3 + 1]
        end
        return make_thing(number, nodes)
    end
    function make_pool(make::F, dice::Dice, pool::Vector{T})::Vector{T} where {F, T}
        numbers = draw!(dice, 4) * 60 + 20
        for place in 1:(draw!(dice, 5) * (draw!(dice, 10) + 1) * 3 + 1)
            push!(pool, make(draw!(dice, numbers))::T)
        end
        return pool
    end

    function run_steps(dice::Dice, pool::Vector{K}, first::IdSet{S}, second::IdSet{T})::Int where {K, S, T}
        total = 7
        for step in 1:(2 * length(pool))
            key = pool[draw!(dice, length(pool)) + 1]
            action = draw!(dice, 8)
            answer = 0
            if action < 3
                answer = 1000 + length(push!(first, key))
            elseif action < 5
                answer = 2000 + length(push!(second, key))
            elseif action == 5
                if key in first
                    answer = answer + 1
                end
                if key in second
                    answer = answer + 2
                end
            elseif action == 6
                if isempty(first)
                    answer = 3
                end
                answer = answer + 10 * length(second)
            elseif first == second
                answer = 5
            end
            total = rem(total * 31 + answer, 1000003)
        end
        return total
    end
    # Then both sets get each key, in two orders, so they are equal. One key more, and they are not.
    function describe_series(dice::Dice, pool::Vector{K}, first::IdSet{S}, second::IdSet{T}, other::K)::String where {K, S, T}
        total = run_steps(dice, pool, first, second)
        for place in eachindex(pool)
            push!(first, pool[place])
            push!(second, pool[length(pool) + 1 - place])
        end
        is_equal = first == second && second == first
        push!(second, other)
        return string(total, " ", length(first), " ", is_equal, " ", first == second, " ", first != second)
    end

    # One series for each kind of key. `text` has the number of the first one.
    function run_kinds(dice::Dice)::String
        nodes = [Node(1), Node(1), Node(2), Node(3), Node(3), Node(4), Node(5)]
        parts = String[]
        push!(parts, describe_series(dice, make_pool(number -> number, dice, Int[]), IdSet{Int}(), IdSet{Int}(), -5))
        push!(parts, describe_series(dice, make_pool(number -> make_float(number), dice, Float64[]), IdSet{Float64}(), IdSet{Any}(), 0.3))
        push!(parts, describe_series(dice, make_pool(number -> string(number), dice, String[]), IdSet{String}(), IdSet{String}(), "other"))
        push!(parts, describe_series(dice, make_pool(number -> Point(number % 9, make_float(number % 11)), dice, Point[]), IdSet{Point}(), IdSet{Thing}(), Point(1, 0.3)))
        push!(parts, describe_series(dice, make_pool(number -> Node(number), dice, Node[]), IdSet{Node}(), IdSet{Node}(), Node(1)))
        push!(parts, describe_series(dice, make_pool(number -> Amount(number), dice, Amount[]), IdSet{Amount}(), IdSet{Any}(), Amount(-12)))
        push!(parts, describe_series(dice, make_pool(number -> make_thing(number, nodes), dice, Thing[]), IdSet{Thing}(), IdSet{Thing}(), Node(1)))
        push!(parts, describe_series(dice, make_pool(number -> make_thing(number, nodes), dice, Thing[]), IdSet{Any}(), IdSet{Thing}(), Point(1, 0.3)))
        push!(parts, describe_series(dice, make_pool(number -> make_any(number, nodes), dice, Any[]), IdSet{Any}(), IdSet{Any}(), "other"))
        push!(parts, describe_series(dice, make_pool(number -> make_optional(number), dice, Union{Nothing,Int}[]), IdSet{Union{Nothing,Int}}(), IdSet{Any}(), -5))
        return join_texts(parts, ",")
    end
    function make_optional(number::Int)::Union{Nothing,Int}
        if number % 5 == 0
            return nothing
        end
        return number
    end
    # The text has the number of the first series and the count of the series of each kind.
    function run_series(text::String)
        numbers = read_numbers(text)
        parts = String[]
        for series in 1:numbers[2]
            push!(parts, run_kinds(Dice(numbers[1] * 1000 + series)))
        end
        return join_texts(parts, "; ")
    end
    function read_numbers(text::String)::Vector{Int}
        numbers = [0]
        for character in text
            if character == ' '
                push!(numbers, 0)
            else
                numbers[length(numbers)] = numbers[length(numbers)] * 10 + (Int(character) - 48)
            end
        end
        return numbers
    end
    """

"""
The calls that do not pass, or that give another result in stock Julia, which has its own `IdSet`. `text` is the program without the functions of the library. The
comparison leaves out a call that comes to a limit, so each call must also pass.
"""
function find_wrong_calls(program, text, calls)
    is_wrong(result) = result.outcome != Giulia.passed
    return [filter(is_wrong, run_calls(program, calls)); find_differences(program, TEXT_FUNCTIONS * text, calls)]
end
