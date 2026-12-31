# The functions of the library for sets: `IdSet{T}` with `push!`, `in`, `length`, `isempty` and `==`. Random series of these calls give what the `IdSet` of
# stock Julia gives, with keys of an exact type and with keys whose type only the run knows.

load_helpers("SetPrograms")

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
