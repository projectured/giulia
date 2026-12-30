# The functions of the library for sets: `IdSet{T}` with `push!`, `in`, `length`, `isempty` and `==`. Random series of these calls give what the `IdSet` of
# stock Julia gives, with keys of an exact type and with keys whose type only the run knows.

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

@testset "10,000 random series give what the `IdSet` of stock Julia gives" begin
    calls = ["run_series" => "$place 50" for place in 1:20]
    for is_direct in (false, true)
        @test find_wrong_calls(compile_program(KNOWN_TEXT * SERIES_PROGRAM; is_direct), SERIES_PROGRAM, is_direct ? calls[1:4] : calls) == []
    end
end

@testset "a set keeps its keys when the memory is searched at each new value" begin
    program = compile_program(KNOWN_TEXT * SERIES_PROGRAM)
    withenv(() -> (@test find_wrong_calls(program, SERIES_PROGRAM, ["run_series" => "$place 1" for place in 101:103]) == []), SEARCH_AT_EACH_VALUE...)
end

"Pairs of two different whole numbers with the same hash in an index. When the hash of a number changes, the test prints the new pairs up to 200,000."
const EQUAL_HASHES = [(18847, 87372), (3915, 43349), (130749, 158690), (129423, 143653)]

"Keys with the same hash, and an index with one hash for each key. Only the first function is a program for stock Julia too."
const PAIR_PROGRAM = """
    # One key alone does not stand for the other one, and a set can have both, between other keys.
    function run_pairs(text::String)
        numbers = read_numbers(text)
        parts = String[]
        for count in [0, 1, 4, 30, 200]
            set = IdSet{Int}()
            open = IdSet{Any}()
            for number in 1:count
                push!(set, -number)
                push!(open, -number)
            end
            push!(set, numbers[1])
            push!(open, numbers[1])
            push!(parts, string(numbers[1] in set, " ", numbers[2] in set, " ", numbers[2] in open, " ", length(set)))
            push!(push!(set, numbers[2]), numbers[1])
            push!(push!(open, numbers[2]), numbers[2])
            push!(parts, string(numbers[1] in set, " ", numbers[2] in set, " ", numbers[1] in open, " ", numbers[2] in open, " ", length(set), " ", length(open), " ", set == open))
        end
        return join_texts(parts, ", ")
    end
    """
const HASH_PROGRAM = """
    function run_hash(text::String)
        numbers = read_numbers(text)
        return string(make_object_hash(objectid(numbers[1])) == make_object_hash(objectid(numbers[2])))
    end
    function run_hashes(text::String)
        parts = String[]
        for number in 1:200000
            push!(parts, string(make_object_hash(objectid(number))))
        end
        return join_texts(parts, " ")
    end
    function add_hash!(index::KeyIndex, key_hash::UInt32)
        if is_full(index)
            make_room!(index)
        end
        add_key_hash!(index, key_hash)
        return nothing
    end
    # The search for a key starts at the place of its hash and ends at an empty place. So the tag of each key must come before one, also with many keys for one hash.
    function run_one_hash(text::String)
        index = KeyIndex()
        for number in 1:read_numbers(text)[1]
            add_hash!(index, UInt32(2147483655))
            add_hash!(index, UInt32(2147483656))
        end
        mask = length(index.places) - 1
        wrong = 0
        for number in 1:length(index.hashes)
            place = (Int(index.hashes[number]) & mask) + 1
            while index.places[place] != UInt32(0) && index.places[place] != make_tag(index.hashes[number], number, mask)
                place = (place & mask) + 1
            end
            if index.places[place] == UInt32(0) || !fits_hash(index.places[place], index.hashes[number], mask)
                wrong = wrong + 1
            end
        end
        return string(length(index.hashes), " ", wrong, " ", length(index.places))
    end
    """

@testset "two keys with one hash are two keys" begin
    program = compile_program(string(KNOWN_TEXT, SERIES_PROGRAM, PAIR_PROGRAM, HASH_PROGRAM))
    pairs = ["$first $second" for (first, second) in EQUAL_HASHES]
    results = run_calls(program, ["run_hash" => pair for pair in pairs])
    has_equal_hashes = all(result -> result.text == "true", results)
    if !has_equal_hashes
        hashes = split(only(run_calls(program, ["run_hashes" => ""])).text)
        order = sortperm(hashes)
        println("the pairs with one hash: ", [minmax(first, second) for (first, second) in zip(order, order[2:end]) if hashes[first] == hashes[second]])
    end
    @test has_equal_hashes
    @test find_wrong_calls(program, SERIES_PROGRAM * PAIR_PROGRAM, ["run_pairs" => pair for pair in [pairs; "3 4"]]) == []
    @test [result.text for result in run_calls(program, ["run_one_hash" => "1", "run_one_hash" => "300"])] == ["2 0 8", "600 0 1024"]
end

"""
The places that a search for each object reads, for objects that got the numbers 1, 2, 3 and so on. The searches for the keys come first, then those for the other objects. A
search that ends at an empty place reads it too.
"""
const STEP_PROGRAM = """
    mutable struct Item
        value::Int
    end
    function count_steps(index::KeyIndex, item::Item)::Int
        key_hash = make_object_hash(objectid(item))
        mask = length(index.places) - 1
        place = (Int(key_hash) & mask) + 1
        steps = 1
        while index.places[place] != UInt32(0)
            tag = index.places[place]
            if fits_hash(tag, key_hash, mask) && index.hashes[Int(tag) & mask] == key_hash
                return steps
            end
            place = (place & mask) + 1
            steps = steps + 1
        end
        return steps
    end
    function describe_steps(set::IdSet{Item}, items::Vector{Item})::String
        steps = [0, 0]
        counts = [0, 0]
        for item in items
            part = 2
            if item in set
                part = 1
            end
            steps[part] = steps[part] + count_steps(set.index, item)
            counts[part] = counts[part] + 1
        end
        return string(counts[1], " ", steps[1], " ", counts[2], " ", steps[2])
    end
    # The first numbers are the keys: the next ones name the same places again when the table is full of them.
    function run_steps(text::String)
        count = parse(Int, text)
        items = Item[]
        for number in 1:4 * count
            item = Item(number)
            if objectid(item) == UInt64(0)
                return "an object has no number"
            end
            push!(items, item)
        end
        set = IdSet{Item}()
        for number in 1:2 * count
            push!(set, items[number])
        end
        full = describe_steps(set, items)
        for number in 1:count
            delete!(set, items[number])
        end
        return string(full, " ", describe_steps(set, items))
    end
    """

@testset "a search for an object reads few places, also when the objects have the numbers 1, 2, 3 and so on" begin
    program = compile_program(string(KNOWN_TEXT, STEP_PROGRAM))
    for count in (5, 80, 300, 340, 1000, 2700)
        numbers = parse.(Int, split(only(run_calls(program, ["run_steps" => string(count)])).text))
        key_count, key_steps, other_count, other_steps, left_count, left_steps, gone_count, gone_steps = numbers
        @test (key_count, other_count, left_count, gone_count) == (2count, 2count, count, 3count)
        # At most two thirds of the places have a key. For random places, a search then reads 2 places for a key and 5 for another object.
        @test key_steps <= 2.5 * key_count
        @test other_steps <= 6 * other_count
        @test left_steps <= 2.5 * left_count
        @test gone_steps <= 6 * gone_count
    end
end

"""
The use of the set in the cells of ProjecturEd: `_remove_repeated_dependencies!` keeps the first dependency of each cell. Up to 32 dependencies it compares each two of
them, and above it takes a set.
"""
const CELL_PROGRAM = """
    abstract type AbstractCell end
    mutable struct ValueCell <: AbstractCell
        value::Any
    end
    struct Dependency
        cell::AbstractCell
        place::Int
    end
    mutable struct ReactiveCell{T} <: AbstractCell
        value::T
        dependencies::Union{Nothing,Vector{Dependency}}
    end
    function remove_repeated_dependencies!(cell::ReactiveCell{T}, limit::Int)::Vector{Dependency} where {T}
        repeats = Dependency[]
        dependencies = cell.dependencies
        if dependencies === nothing || length(dependencies) < 2
            return repeats
        end
        kept = 0
        if length(dependencies) <= limit
            for index in eachindex(dependencies)
                dependency = dependencies[index]
                is_repeat = false
                for place in 1:kept
                    if dependencies[place].cell === dependency.cell
                        is_repeat = true
                        break
                    end
                end
                if is_repeat
                    push!(repeats, dependency)
                else
                    kept = kept + 1
                    dependencies[kept] = dependency
                end
            end
        else
            seen = IdSet{AbstractCell}()
            for index in eachindex(dependencies)
                dependency = dependencies[index]
                if dependency.cell in seen
                    push!(repeats, dependency)
                    continue
                end
                push!(seen, dependency.cell)
                kept = kept + 1
                dependencies[kept] = dependency
            end
        end
        resize!(dependencies, kept)
        return repeats
    end
    function describe_dependencies(dependencies::Vector{Dependency})
        parts = String[]
        for dependency in dependencies
            push!(parts, string(dependency.place))
        end
        return join_texts(parts, " ")
    end
    # The text has the number of the dice, the count of the dependencies, and the limit up to which there is no set.
    function run_dependencies(text::String)
        numbers = read_numbers(text)
        dice = Dice(numbers[1])
        cells = AbstractCell[]
        for number in 1:(numbers[2] ÷ 2 + 1)
            kind = draw!(dice, 3)
            if kind == 0
                push!(cells, ValueCell(1))
            elseif kind == 1
                push!(cells, ReactiveCell{Int}(1, nothing))
            else
                push!(cells, ReactiveCell{String}("1", nothing))
            end
        end
        dependencies = Dependency[]
        for place in 1:numbers[2]
            push!(dependencies, Dependency(cells[draw!(dice, length(cells)) + 1], place))
        end
        cell = ReactiveCell{Any}(nothing, dependencies)
        repeats = remove_repeated_dependencies!(cell, numbers[3])
        return string(describe_dependencies(dependencies), "; ", describe_dependencies(repeats))
    end
    """

@testset "the cells keep the first dependency of each cell" begin
    program = compile_program(KNOWN_TEXT * SERIES_PROGRAM * CELL_PROGRAM)
    sizes = [0, 1, 2, 31, 32, 33, 34, 60, 100, 300]
    @test find_wrong_calls(program, SERIES_PROGRAM * CELL_PROGRAM, ["run_dependencies" => "$(17 * size + limit) $size $limit" for size in sizes for limit in (32, 0)]) == []
    # The set gives what the comparison of each two dependencies gives.
    results = [run_calls(program, ["run_dependencies" => "$size $size $limit" for size in sizes]) for limit in (0, 1000)]
    @test [result.text for result in results[1]] == [result.text for result in results[2]] && all(result -> result.outcome == Giulia.passed, results[1])
    withenv(() -> (@test find_wrong_calls(program, SERIES_PROGRAM * CELL_PROGRAM, ["run_dependencies" => "5 40 32"]) == []), SEARCH_AT_EACH_VALUE...)
end

"How a program makes, holds and passes a set, and keys of another type."
const USE_PROGRAM = """
    struct Holder{T}
        seen::IdSet{T}
        other::Union{Nothing,IdSet{T}}
    end
    function make_set(items::Vector{T})::IdSet{T} where {T}
        set = IdSet{T}()
        for item in items
            push!(set, item)
        end
        return set
    end
    function make_holder(set::IdSet{T}, has_other::Bool)::Holder{T} where {T}
        if has_other
            return Holder{T}(set, IdSet{T}())
        end
        return Holder{T}(set, nothing)
    end
    function describe_set(set, item)
        return string(length(set), " ", isempty(set), " ", item in set, " ", in(1, set), " ", !("a" in set), " ", set == set, " ", isequal(set, set), " ", set isa AbstractSet, " ", set isa IdSet{Int}, " ", set isa AbstractSet{Any}, " ",
            set == [1], " ", set === item)
    end
    # In most calls here, only the run knows the type of the keys.
    function run_uses(text::String)
        numbers = read_numbers(text)
        parts = String[]
        lists = Any[numbers, ["a", "b", "a"], Any[1, 1.0, true, "a", nothing, 1], Int[], [[1], [1]], Any[Int, Float64, Int]]
        sets = IdSet{Any}()
        for items in lists
            set = make_set(items)
            push!(sets, set)
            push!(parts, string(describe_set(set, 1), " ", describe_set(set, set), " ", set in sets, " ", make_set(items) in sets, " ", make_set(items) == set, " ", set == make_set(numbers)))
            holder = make_holder(set, true)
            push!(parts, string(holder.seen === set, " ", isempty(holder.other), " ", make_holder(set, false).other === nothing))
        end
        push!(sets, sets)
        test = in
        return string(join_texts(parts, ", "), "; ", length(sets), " ", sets in sets, " ", test(sets, sets))
    end
    function add_values!(set::IdSet{T}, values::Vector{Any})::String where {T}
        parts = String[]
        for value in values
            before = length(set)
            try
                push!(set, value)
                push!(parts, string(length(set) - before))
            catch exception
                push!(parts, string(exception isa TypeError, " ", length(set) - before, " ", value in set))
            end
        end
        return join_texts(parts, " ")
    end
    # A key of another type throws, and the set stays as it was.
    function run_wrong_keys(text::String)
        values = Any[1, 1.5, "a", nothing, 2, 1.0, Point(1, 2.0), Node(1), 1]
        return join_texts([add_values!(IdSet{Int}(), values), add_values!(IdSet{Float64}(), values), add_values!(IdSet{Union{Nothing,String}}(), values), add_values!(IdSet{Thing}(), values),
            add_values!(IdSet{Any}(), values)], ", ")
    end
    function run_wrong_key(text::String)
        set = IdSet{Float64}()
        try
            push!(set, 1)
        catch exception
            return string(exception isa TypeError, " ", length(set), " ", 1.0 in set)
        end
        return "no exception"
    end
    """

@testset "a program holds and passes a set, and a key of another type throws" begin
    calls = ["run_uses" => "1 2 1", "run_uses" => "5", "run_wrong_keys" => "", "run_wrong_key" => ""]
    for is_direct in (false, true)
        @test find_wrong_calls(compile_program(KNOWN_TEXT * SERIES_PROGRAM * USE_PROGRAM; is_direct), SERIES_PROGRAM * USE_PROGRAM, calls) == []
    end
end

"A program without a set. Each function calls the functions that the group for sets has methods for."
const PLAIN_PROGRAM = """
    struct Item
        number::Int
        name::String
    end
    function run_items(text::String)
        items = Item[]
        for number in 1:ncodeunits(text)
            push!(items, Item(number, text))
        end
        return string(length(items), " ", isempty(items), " ", isempty(text), " ", Item(1, text) in items, " ", items == items, " ", Item(1, text) == Item(1, text), " ", 1 in [1, 2])
    end
    function run_open(text::String)
        values = Any[[1], text, Item(1, text)]
        push!(values[1], 2)
        return string(length(values[1]), " ", 1 in values[1], " ", values[1] == values[2])
    end
    """

"The text for LLVM of each slot of a program. The slots in `numbers` keep their numbers."
function read_codes(text, numbers; is_direct)
    program = compile_program(make_stored_block, text, numbers; is_direct)
    names = program.questions.names.texts
    return Dict(map(collect(keys(program.offsets))) do slot
        code = Compiler.read_code(program.questions, get_answer(program.questions, is_direct && startswith(slot, "select ") ? Compiler.ASK_DIRECT_CODE : Compiler.ASK_CODE, slot))
        slot => Compiler.fill_slot_numbers(code.text, [numbers[names[name]] for name in code.slots])
    end)
end

@testset "a program without a set keeps its machine code when it has the group for sets" begin
    for is_direct in (false, true)
        numbers = Dict{String,Int}()
        before, after = (read_codes(text * PLAIN_PROGRAM, numbers; is_direct) for text in (OTHER_TEXT, KNOWN_TEXT))
        @test keys(before) ⊆ keys(after)
        # Only a list of the methods for a call with an open value has one more method, and the code that reads this list.
        changed = [slot for (slot, code) in before if after[slot] != code]
        @test !isempty(changed) && all(slot -> startswith(slot, "methods ") || startswith(slot, "select "), changed)
        @test all(slot -> contains(slot, "Any"), changed)
    end
end

"Calls with a key that the collection `items` can not take. The number of the key changes with the type, or an `IdSet` and an `IdDict` get a key of another type."
const WRONG_KEY_CALLS = [("Dict{Float32,Int}(0.5f0 => 1)", "items[0.1] = 2"), ("Dict{Float32,Int}()", "get!(items, 0.1, 2)"), ("Dict{Float32,Int}()", "get!(() -> 2, items, 0.1)"), ("Set{Float32}([0.5])", "push!(items, 0.1)"),
                         ("Set{Float32}()", "union!(items, [0.5, 0.1])"), ("Set{Int}()", "push!(items, 2.5)"), ("Set{UInt8}()", "push!(items, 300)"), ("IdSet{Float64}()", "push!(items, 1)"), ("IdDict{Float64,Int}()", "items[1] = 2"),
                         ("IdDict{String,Int}()", "get!(items, Any[2][1], 2)"), ("Dict{Float32,Int}()", "items[Any[0.1][1]] = 2")]
const WRONG_KEY_BODIES = ["""
    items = $items
    try
        $call
    catch exception
        if exception isa TypeError
            return string(exception.func, "|", exception.context, "|", length(items))
        end
        return string(typeof(exception), length(items))
    end
    return "no exception"
    """ for (items, call) in WRONG_KEY_CALLS]

const UNION_CALLS = ["union([\"a\", \"b\"], [\"b\", \"c\"])", "union([2, 1, 2], [1, 3, 3])", "union(Int[], Int[])", "union(Int[], [1, 1])", "union([1, 1], Int[])", "union([1, 1])", "union(3:5)", "union([4], 2:5)", "union(1:2, 2:4)",
                     "union([1, 2], [2], [3, 1], [5])", "union(String[], [\"a\"], [\"a\", \"b\"])", "union(Any[1, \"a\"], [1, 2])", "union([1, 2], Any[1.0, \"a\"])", "union(Any[], [1])", "union([0.0, NaN], [-0.0, NaN])",
                     "union([1, 2], Set([2]))", "union(UInt8[1], UInt8[2, 1], UInt8[2])", "union(Real[1, 2.5], [2, 3])", "union([:a], [:b, :a])", "union([(1, 2)], [(1, 2), (2, 3)])", "union(['a'], ['a', 'b'])",
                     "union(Any[[1, 2]][1], Any[[2, 3]][1])", "union(Any[Set([1])][1], [1])", "union([1], Any[[2]][1], 3:4)", "union([1], [2], [1, 3], Any[[4, 2]][1], 3:5)", "union(Any[[1.5, 1.5]][1])"]
const KEPT_KEY_CALLS = [
    ["items = $items\nfirst = in!($key, items)\nsecond = in!($key, items)\nreturn string(first, second, length(items), typeof(items), $key in items)" for (items, key) in
        (("Set{Int}()", "3"), ("Set([3])", "3"), ("Set{Any}([1])", "1.0"), ("Set{Any}()", "\"a\""), ("Set{Float32}()", "0.1"), ("Set{Float64}([1.0])", "1"), ("Set{String}()", "SubString(\"abc\", 2)"), ("IdSet{Any}([1])", "1.0"),
         ("IdSet{Any}([1])", "1"), ("Set{Int}()", "2.0"), ("Set{Int}()", "2.5"), ("Set{Union{Nothing,Int}}()", "nothing"), ("Set{Int}()", "Any[4][1]"))];
    "items = Set{Int}()\nadded = 0\nfor number in 1:500\n    if !in!(number % 100, items)\n        added = added + 1\n    end\nend\nreturn string(added, length(items))";
    "items = Set([1])\nreturn string(sizehint!(items, 100) === items, length(items), sizehint!(Set{String}(), 0), sizehint!(IdSet{Int}(), 5) === nothing)"]

# The key of a dictionary is the object that `getkey` gives, also for an equal key of another type.
const GET_KEY_CALLS = ["getkey(Dict(\"a\" => 1), \"a\", nothing)", "getkey(Dict(\"a\" => 1), \"b\", nothing)", "getkey(Dict(\"a\" => 1), SubString(\"xa\", 2), 0)", "typeof(getkey(Dict(\"a\" => 1), SubString(\"xa\", 2), 0))", "getkey(Dict(1 => 2), 1.0, \"none\")",
                       "getkey(Dict{Any,Any}(1.0 => 2), 1, \"none\")", "getkey(Dict{String,Int}(), \"a\", 'd')"]

# One program for all of them, because each program with the library costs much.
@testset "the union of lists, a key that a set gets when it does not have it, the key of a dictionary, and a key that a collection can not take" begin
    bodies = [["result = $call\nreturn string(result, typeof(result))" for call in UNION_CALLS]; KEPT_KEY_CALLS; write_body.(GET_KEY_CALLS); WRONG_KEY_BODIES]
    @test compare_bodies(CALL_LIBRARY * read_groups("iterator.gl"), "", bodies; julia_head = "using Base: IdSet\n") == []
end
