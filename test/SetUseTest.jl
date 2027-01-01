# The use of the sets of the library: the cells of ProjecturEd, a program that holds and passes a set, a program without a set, the union of lists, and a key that a collection can not
# take. The results are those of stock Julia.

load_helpers("SetPrograms")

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
    @test compare_bodies(CALL_LIBRARY * read_groups("iterator.gl", "joinedset.gl"), "", bodies; julia_head = "using Base: IdSet\n") == []
end
