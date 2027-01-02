# The functions of the library for `Dict`, `IdDict`, `Set` and the edits of `IdSet`. Random series of calls give what a simple dictionary with the same order gives in stock
# Julia. This model is a list of entries, and it searches each key from the start. It takes `==`, `hash`, `filter` and the print from stock Julia.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const DICTIONARY_GROUPS = ["pair.gl", "set.gl", "joinedset.gl", "type.gl", "reference.gl", "range.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]
const DICTIONARY_LIBRARY = string(join(map(read_library_group, DICTIONARY_GROUPS), "\n"), "\n", TEXT_FUNCTIONS)

"The setting that makes the run process search the memory at each new value, and check each search."
const SEARCH_AT_EACH_VALUE = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")

"The model in stock Julia. A program in a module with these four names has the order in which it puts the keys in."
const MODEL_TEXT = """
    abstract type ModelDict{K,V} <: AbstractDict{K,V} end
    mutable struct Dict{K,V} <: ModelDict{K,V}
        entries::Vector{Union{Nothing,Pair{K,V}}}
        added::Int
        Dict{K,V}() where {K,V} = new{K,V}([], 0)
    end
    mutable struct IdDict{K,V} <: ModelDict{K,V}
        entries::Vector{Union{Nothing,Pair{K,V}}}
        added::Int
        IdDict{K,V}() where {K,V} = new{K,V}([], 0)
    end
    fill_model!(d, entries) = (foreach(((k, v),) -> d[k] = v, entries); d)
    Dict() = Dict{Any,Any}()
    IdDict() = IdDict{Any,Any}()
    Dict{K,V}(entries) where {K,V} = fill_model!(Dict{K,V}(), entries)
    IdDict{K,V}(entries) where {K,V} = fill_model!(IdDict{K,V}(), entries)
    Dict(entries::Vector{Pair{K,V}}) where {K,V} = Dict{K,V}(entries)
    Dict(entries::Vector{Tuple{K,V}}) where {K,V} = Dict{K,V}(entries)
    Dict(entries::AbstractDict{K,V}) where {K,V} = Dict{K,V}(entries)
    is_model_key(::Dict, a, b) = isequal(a, b)
    is_model_key(::IdDict, a, b) = a === b
    find_model(d::ModelDict, key) = something(findfirst(entry -> entry !== nothing && is_model_key(d, entry.first, key), d.entries), 0)
    make_model_key(::Dict{K}, key) where {K} = (made = convert(K, key); isequal(made, key) || throw(ArgumentError("no key")); made)
    make_model_key(::IdDict{K}, key) where {K} = key::K
    Base.length(d::ModelDict) = count(!isnothing, d.entries)
    Base.haskey(d::ModelDict, key) = find_model(d, key) != 0
    Base.get(d::ModelDict, key, default) = (n = find_model(d, key); n == 0 ? default : d.entries[n].second)
    Base.get(make::Base.Callable, d::ModelDict, key) = (n = find_model(d, key); n == 0 ? make() : d.entries[n].second)
    Base.getindex(d::ModelDict, key) = (n = find_model(d, key); n == 0 ? throw(KeyError(key)) : d.entries[n].second)
    function Base.setindex!(d::ModelDict{K,V}, value, key) where {K,V}
        made, n = make_model_key(d, key), find_model(d, key)
        n == 0 && (push!(d.entries, nothing); d.added += 1)
        d.entries[n == 0 ? end : n] = Pair{K,V}(n == 0 || d isa Dict ? made : d.entries[n].first, value)
        return d
    end
    Base.get!(d::ModelDict, key, default) = haskey(d, key) ? d[key] : (d[key] = default; d[key])
    Base.get!(make::Base.Callable, d::ModelDict, key) = haskey(d, key) ? d[key] : (value = make(); d[key] = value; d[key])
    Base.delete!(d::ModelDict, key) = (n = find_model(d, key); n != 0 && (d.entries[n] = nothing); d)
    Base.pop!(d::ModelDict, key) = (value = d[key]; delete!(d, key); value)
    Base.pop!(d::ModelDict, key, default) = haskey(d, key) ? pop!(d, key) : default
    function Base.pop!(d::ModelDict)
        n = findlast(!isnothing, d.entries)
        n === nothing && throw(ArgumentError("dict must be non-empty"))
        entry = d.entries[n]
        d.entries[n] = nothing
        return entry
    end
    Base.empty!(d::ModelDict) = (fill!(d.entries, nothing); d)
    Base.copy(d::T) where {T<:ModelDict} = T(d)
    Base.merge(d::ModelDict, other::AbstractDict) = merge!(copy(d), other)
    Base.merge(combine::Function, d::ModelDict, other::AbstractDict) = merge!(combine, copy(d), other)
    Base.empty(::Dict, ::Type{K}, ::Type{V}) where {K,V} = Dict{K,V}()
    Base.empty(::IdDict, ::Type{K}, ::Type{V}) where {K,V} = IdDict{K,V}()
    function Base.iterate(d::ModelDict, state = (1, d.added))
        d.added == state[2] || error("a loop can not go on after a new key in its set or its dictionary; collect the keys first, or put the new keys in after the loop")
        n = findnext(!isnothing, d.entries, state[1])
        return n === nothing ? nothing : (d.entries[n], (n + 1, state[2]))
    end
    abstract type ModelSet{T} <: AbstractSet{T} end
    struct Set{T} <: ModelSet{T}
        dict::Dict{T,Nothing}
        Set{T}() where {T} = new{T}(Dict{T,Nothing}())
    end
    struct IdSet{T} <: ModelSet{T}
        dict::IdDict{T,Nothing}
        IdSet{T}() where {T} = new{T}(IdDict{T,Nothing}())
    end
    Set() = Set{Any}()
    IdSet() = IdSet{Any}()
    Set{T}(items) where {T} = union!(Set{T}(), items)
    IdSet{T}(items) where {T} = union!(IdSet{T}(), items)
    Set(items::Vector{T}) where {T} = Set{T}(items)
    Set(items::AbstractSet{T}) where {T} = Set{T}(items)
    Base.length(s::ModelSet) = length(s.dict)
    Base.in(key, s::ModelSet) = haskey(s.dict, key)
    Base.push!(s::ModelSet, key) = (s.dict[key] = nothing; s)
    Base.delete!(s::ModelSet, key) = (delete!(s.dict, key); s)
    Base.pop!(s::ModelSet) = isempty(s) ? throw(ArgumentError("set must be non-empty")) : pop!(s.dict).first
    function Base.pop!(s::ModelSet, key)
        n = find_model(s.dict, key)
        n == 0 && throw(KeyError(key))
        found = s.dict.entries[n].first
        s.dict.entries[n] = nothing
        return found
    end
    Base.pop!(s::ModelSet, key, default) = key in s ? pop!(s, key) : default
    Base.empty!(s::ModelSet) = (empty!(s.dict); s)
    Base.copy(s::T) where {T<:ModelSet} = T(s)
    Base.copymutable(s::ModelSet) = copy(s)
    Base.emptymutable(::Set, ::Type{T}) where {T} = Set{T}()
    Base.emptymutable(::IdSet, ::Type{T}) where {T} = IdSet{T}()
    Base.copymutable(s::Base.KeySet{K,<:ModelDict}) where {K} = Set{K}(s)
    Base.iterate(s::ModelSet, state...) = (next = iterate(s.dict, state...); next === nothing ? nothing : (next[1].first, next[2]))
    Base.union!(s::ModelSet, items) = (foreach(item -> push!(s, item), items); s)
    Base.union(s::ModelSet, items) = union!(copy(s), items)
    Base.setdiff!(s::ModelSet, items) = (foreach(item -> delete!(s, item), items); s)
    Base.setdiff(s::ModelSet, items) = setdiff!(copy(s), items)
    Base.intersect!(s::ModelSet, other::AbstractSet) = (foreach(item -> item in other || delete!(s, item), collect(s)); s)
    Base.filter!(test, s::ModelSet) = (foreach(item -> test(item) || delete!(s, item), collect(s)); s)
    Base.filter(test, s::ModelSet) = filter!(test, copy(s))
    """

"""
The steps of a series, which call each function of a dictionary and of a set. With keys of an exact type, the compiler knows each method. With keys of the type `Any`, the run
selects each method that takes a key.
"""
const STEPS = """
    function take_step!(dice::Dice, step::Int, action::Int, pool::Vector{P}, place::Int, first::D, second::D)::Int where {P, D<:AbstractDict}
        key = pool[place]
        if action < 6
            first[key] = step
            return length(first)
        elseif action < 9
            second[key] = step
            return length(second)
        elseif action < 13
            return length(delete!(first, key))
        elseif action == 13
            return pop!(second, key, -1)
        elseif action == 14 && length(first) > 0
            entry = pop!(first)
            return add_text(entry.second, describe_key(entry.first))
        elseif action == 15
            return get(first, key, -1) + 3 * get(() -> step, second, key)
        elseif action == 16
            return get!(first, key, step) + 3 * get!(() -> step + 1, second, key)
        elseif action == 17 && haskey(first, key)
            return first[key]
        elseif action == 18
            return add_entries(5, first)
        elseif action == 19
            return add_keys(5, keys(first)) + sum_values(values(second))
        elseif action == 20
            limit = draw!(dice, 5) + 1
            for (other, value) in first
                if value % limit == 0
                    delete!(first, other)
                end
            end
            return length(first)
        elseif action == 21
            limit = draw!(dice, 5) + 1
            filter!(entry -> entry.second % limit != 1, second)
            return add_entries(9, filter(entry -> entry.second % 2 == 0, second))
        elseif action == 22
            return add_entries(9, merge(first, second)) + add_entries(9, merge((a, b) -> a * 2 + b, second, first))
        elseif action == 23
            merge!(first, second)
            return length(first)
        elseif action == 24 && draw!(dice, 4) == 0
            empty!(first)
            return length(first)
        elseif action == 25
            other = copy(first)
            other[key] = step
            delete!(other, key)
            again = Dict(first)
            again[key] = step
            delete!(again, pool[1])
            return add_entries(9, other) + add_entries(9, again) + length(first)
        elseif action == 26
            return describe_equal(first, second) + 10 * describe_equal(first, copy(first))
        elseif action == 27
            total = 0
            try
                for (other, value) in first
                    total = total + value
                    first[key] = step
                end
            catch
                total = -total
            end
            return total
        end
        return 0
    end
    function run_steps(dice::Dice, pool::Vector{P}, first::D, second::D)::String where {P, D<:AbstractDict}
        total = 7
        for step in 1:(3 * length(pool) + 20)
            place = draw!(dice, length(pool)) + 1
            total = rem(total * 31 + take_step!(dice, step, draw!(dice, 28), pool, place, first, second), 1000003)
        end
        return string(total, " ", length(first), " ", add_entries(3, first), " ", add_entries(3, second))
    end

    function take_set_step!(dice::Dice, action::Int, pool::Vector{P}, place::Int, first::U, second::U)::Int where {P, U<:AbstractSet}
        key = pool[place]
        if action < 6
            push!(first, key)
            return length(first)
        elseif action < 9
            push!(second, key)
            return length(second)
        elseif action < 13
            return length(delete!(first, key))
        elseif action == 13
            return add_text(1, describe_key(pop!(second, key, -1)))
        elseif action == 14 && length(first) > 0
            return add_text(1, describe_key(pop!(first)))
        elseif action == 15 && key in first
            return add_text(1, describe_key(pop!(first, key)))
        elseif action == 16
            return add_keys(5, first)
        elseif action == 17
            count = 0
            for other in first
                count = count + 1
                if count % 3 == 0
                    delete!(first, other)
                end
            end
            return length(first)
        elseif action == 18
            return add_keys(add_keys(1, union(first, second)), intersect(first, second))
        elseif action == 19
            return add_keys(add_keys(1, setdiff(first, second)), filter(other -> !(other in second), first))
        elseif action == 20
            return length(union!(first, second))
        elseif action == 21
            return length(setdiff!(second, first))
        elseif action == 22 && draw!(dice, 3) == 0
            return length(intersect!(first, second))
        elseif action == 23
            return describe_equal(first, second) + 10 * describe_equal(first, copy(first))
        elseif action == 24 && issubset(first, second)
            return 7
        elseif action == 25 && draw!(dice, 4) == 0
            empty!(first)
            return length(first)
        elseif action == 26
            other = Set(first)
            push!(other, key)
            delete!(other, pool[1])
            return add_keys(3, other) + length(collect(first))
        end
        return 0
    end
    function run_set_steps(dice::Dice, pool::Vector{P}, first::U, second::U)::String where {P, U<:AbstractSet}
        total = 7
        for step in 1:(3 * length(pool) + 20)
            place = draw!(dice, length(pool)) + 1
            total = rem(total * 31 + take_set_step!(dice, draw!(dice, 27), pool, place, first, second), 1000003)
        end
        return string(total, " ", length(first), " ", add_keys(3, first), " ", add_keys(3, second))
    end
    """

"""
Random series with two dictionaries, or two sets, and the keys of one pool. A pool has keys that are equal and not identical, and keys that stand in it more than one time.
The number that a series gives has each answer of each step in it, and the value of an entry is the number of its step, so it also has the order of the entries.
"""
const SERIES_PROGRAM = string("""
    mutable struct Node
        value::Int
    end
    # Two amounts are equal when they differ by a number of dozens.
    struct Amount
        value::Int
    end
    function Base.:(==)(first::Amount, second::Amount)
        return (first.value - second.value) % 12 == 0
    end
    # `UInt` is another name of `UInt64`, so this method gives the place of each key that is an amount.
    function Base.hash(amount::Amount, seed::UInt)
        return hash(((amount.value % 12) + 12) % 12, seed)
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
    function make_optional(number::Int)::Union{Nothing,Int}
        if number % 5 == 0
            return nothing
        end
        return number
    end
    function make_any(number::Int, nodes::Vector{Node})::Any
        kind = number % 13
        if kind == 0
            return number % 20
        elseif kind == 1
            return make_float(number % 20)
        elseif kind == 2
            return string(number % 40)
        elseif kind == 3
            return nothing
        elseif kind == 4
            return Amount(number)
        elseif kind == 5
            return UInt8(number % 20)
        elseif kind == 6
            return number % 2 == 0
        elseif kind == 7
            return Char(number % 300)
        elseif kind == 8
            return (nodes[number % length(nodes) + 1], number % 3)
        elseif kind == 9
            return Symbol(string("s", number % 40))
        elseif kind == 10
            return Float32(number % 20)
        elseif kind == 11
            return 1.0 * (number % 20)
        end
        return nodes[number % length(nodes) + 1]
    end
    function make_pool(make::F, dice::Dice, pool::Vector{T})::Vector{T} where {F, T}
        numbers = draw!(dice, 4) * 60 + 20
        for place in 1:(draw!(dice, 5) * (draw!(dice, 6) + 1) * 2 + 1)
            push!(pool, make(draw!(dice, numbers))::T)
        end
        return pool
    end
    function describe_key(key::Any)::String
        if key isa Node
            return string("node", key.value)
        elseif key isa Tuple
            return "tuple"
        elseif key isa Amount
            return string("amount", key.value)
        end
        return repr(key)
    end
    function add_text(total::Int, text::String)::Int
        for place in 1:ncodeunits(text)
            total = rem(total * 31 + Int(codeunit(text, place)), 1000003)
        end
        return total
    end
    # A number for the entries in their order.
    function add_entries(total::Int, table::D)::Int where {D<:AbstractDict}
        for (key, value) in table
            total = rem(add_text(total, describe_key(key)) * 31 + value, 1000003)
        end
        return total
    end
    function add_keys(total::Int, set::U)::Int where {U<:AbstractSet}
        for key in set
            total = add_text(total, describe_key(key))
        end
        return total
    end

    function sum_values(values::I)::Int where {I}
        total = 0
        for value in values
            total = rem(total * 7 + value, 1000003)
        end
        return total
    end
    function describe_equal(first::D, second::D)::Int where {D}
        answer = 0
        if first == second
            answer = answer + 1
        end
        if isequal(first, second)
            answer = answer + 2
        end
        if hash(first) == hash(second)
            answer = answer + 4
        end
        return answer
    end
    # One series for each kind of key.
    function run_kinds(dice::Dice)::String
        nodes = [Node(1), Node(1), Node(2), Node(3), Node(3), Node(4), Node(5)]
        parts = String[]
        push!(parts, run_steps(dice, make_pool(number -> number, dice, Int[]), Dict{Int,Int}(), Dict{Int,Int}()))
        push!(parts, run_steps(dice, make_pool(number -> make_float(number), dice, Float64[]), Dict{Float64,Int}(), Dict{Float64,Int}()))
        push!(parts, run_steps(dice, make_pool(number -> string(number), dice, String[]), Dict{String,Int}(), Dict{String,Int}()))
        push!(parts, run_steps(dice, make_pool(number -> Amount(number), dice, Amount[]), Dict{Amount,Int}(), Dict{Amount,Int}()))
        push!(parts, run_steps(dice, make_pool(number -> make_any(number, nodes), dice, Any[]), Dict{Any,Int}(), Dict{Any,Int}()))
        push!(parts, run_steps(dice, make_pool(number -> make_optional(number), dice, Union{Nothing,Int}[]), Dict{Union{Nothing,Int},Int}(), Dict{Union{Nothing,Int},Int}()))
        push!(parts, run_steps(dice, make_pool(number -> make_any(number, nodes), dice, Any[]), IdDict{Any,Int}(), IdDict{Any,Int}()))
        push!(parts, run_steps(dice, make_pool(number -> Node(number), dice, Node[]), IdDict{Node,Int}(), IdDict{Node,Int}()))
        push!(parts, run_set_steps(dice, make_pool(number -> string(number), dice, String[]), Set{String}(), Set{String}()))
        push!(parts, run_set_steps(dice, make_pool(number -> make_any(number, nodes), dice, Any[]), Set{Any}(), Set{Any}()))
        push!(parts, run_set_steps(dice, make_pool(number -> make_any(number, nodes), dice, Any[]), IdSet{Any}(), IdSet{Any}()))
        push!(parts, run_set_steps(dice, make_pool(number -> number, dice, Int[]), IdSet{Int}(), IdSet{Int}()))
        return join_texts(parts, ",")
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
    """, STEPS)

"The calls that do not pass, or that give another result with the model in stock Julia."
function find_wrong_calls(program, text, calls)
    is_wrong(result) = result.outcome != Giulia.passed
    return [filter(is_wrong, run_calls(program, calls)); find_differences(program, string(MODEL_TEXT, TEXT_FUNCTIONS, text), calls)]
end

@testset "10,000 random series give what a dictionary with the same order gives in stock Julia" begin
    calls = ["run_series" => "$place 40" for place in 1:21]
    for is_direct in (false, true)
        program = compile_program(DICTIONARY_LIBRARY * SERIES_PROGRAM; is_direct)
        @test find_wrong_calls(program, SERIES_PROGRAM, is_direct ? calls[1:3] : calls) == []
        withenv(() -> (@test find_wrong_calls(program, SERIES_PROGRAM, ["run_series" => "50 1"]) == []), SEARCH_AT_EACH_VALUE...)
    end
end
