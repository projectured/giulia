# Arrays with the elements of a list, `[header, rows...]` and `Cell[cell, row...]`. Each run is compared with stock Julia.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText")

const LIST_ARRAYS = TEXT_FUNCTIONS * """
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Ring <: Shape
        size::Int
    end
    mutable struct Item
        value::Any
    end
    # The text of an array, with its type.
    function show_array(items)
        return string(typeof(items), " ", items)
    end
    function collect_numbers(first, items)
        return Int[first, items...]
    end
    function collect_floats(items...)
        return Float64[items...]
    end
    function collect_all(items)
        return Any[items..., nothing]
    end
    function collect_texts(items)
        return String[items...]
    end
    # Without a written type, the values give the type.
    function gather(items...)
        return [items...]
    end
    function gather_behind(first, items)
        return [first, items...]
    end
    function copy_numbers(items::Vector{Int})
        return [items...]
    end
    function add_number(first::Int, items::Vector{Int})
        return [first, items...]
    end
    function add_last(last::Int, items::Vector{Float64})
        return [items..., last]
    end
    # The type parameter of a method.
    function collect_same(first::T, rest::T...) where {T}
        return T[first, rest...]
    end
    function double(items::Vector{T}) where {T}
        return T[items..., items...]
    end
    function copy_same(items::Vector{T}) where {T}
        return [items...]
    end
    function nest(items::Vector{T}, more) where {T}
        return Vector{T}[items, more...]
    end
    # Arrays of structs.
    function measure(shapes::Vector{Shape})
        total = 0
        for shape in shapes
            if shape isa Box
                total = total + shape.size
            else
                total = total + 100
            end
        end
        return total
    end
    function measure_all(shapes...)
        return measure(Shape[shapes...])
    end
    function add_box(boxes...)
        list = Box[boxes...]
        push!(list, Box(9))
        return length(list)
    end
    function change_item(item::Item, items::Vector{Item})
        list = Item[item, items...]
        item.value = 7
        return (list[1].value, length(list), list[2] === items[1])
    end
    # The code makes all values first, from left to right, and then the array.
    function note(log::Vector{Int}, value)
        push!(log, length(log))
        return value
    end
    function list_two(log::Vector{Int})
        push!(log, 90 + length(log))
        return [7, 8]
    end
    function collect_in_order(value)
        log = Int[]
        try
            items = Int[note(log, 1), list_two(log)..., note(log, value), list_two(log)...]
            push!(log, length(items))
        catch
            push!(log, 100)
        end
        return log
    end
    # An array with lists inside of other expressions.
    function find_number(number, items...)
        for item in Any[items...]
            if item == number
                return true
            end
        end
        return false
    end
    function add_later(items::Vector{Int})
        return (number -> Int[number, items...])(5)
    end
    function find_place(items::Vector{Int})
        return items[Int[items...][end]]
    end
    function pass_array(items::Vector{Int})
        return max_size(Int[items...]..., length([Int[items..., 1]..., 2]))
    end
    function max_size(sizes...)
        return sizes
    end
    function make_numbers(count::Int)
        numbers = Int[]
        for number in 1:count
            push!(numbers, number)
        end
        return numbers
    end
    # Each round makes an array of objects again, so the memory of the old ones comes back.
    function copy_often(count::Int)
        pairs = Any[]
        for index in 1:count
            push!(pairs, (index, "a"))
        end
        for round in 1:50
            pairs = Any[pairs...]
        end
        return ([pairs...][count], length(pairs))
    end
    """

const LIST_ARRAY_CALLS = [
    "collect_numbers(1, [2, 3])", "collect_numbers(1, Int[])", "collect_numbers(1, (2, 3))", "collect_numbers(1.0, [2.0, 3.0])", "collect_numbers(1, Any[2, 'a'])", "collect_numbers(1, [2.5])",
    "collect_numbers(\"a\", [2])", "collect_floats()", "collect_floats(1, 2.5, UInt8(3))", "collect_floats(1, \"a\")", "collect_all([1, 2])", "collect_all((1, \"a\", (2, 3)))",
    "collect_all(\"aé\")", "collect_texts([\"a\", \"b\"])", "collect_texts([1])", "collect_texts(String[])", "Int[(1, 2)...]", "Int[1, (2, 3)..., 4]", "Int[5...]", "Char[\"ab\"..., 'c']",
    "Union{Int,String}[[1, 2]..., \"a\"]", "Vector{Int}[[[1], [2]]..., [3]]", "Tuple{Int,Int}[[(1, 2)]..., (3, 4)]",
    "gather()", "gather(1)", "gather(1, 2)", "gather(1, 2.5)", "gather(\"a\", \"b\")", "gather([1], [2])", "gather(nothing)", "gather('a', 'b')", "gather(:a, :b)", "gather_behind(1, [2, 3])",
    "gather_behind(1, Int[])", "gather_behind(1, [2.5])", "gather_behind(\"a\", [\"b\"])", "copy_numbers([1, 2])", "copy_numbers(Int[])", "add_number(1, [2, 3])", "add_number(1, Int[])",
    "add_last(1, [2.5])", "add_last(1, Float64[])", "[(1, 2)...]", "[(1, 2.5)...]", "[()...]", "[1, ()...]", "[(\"a\",)..., \"b\"]", "[5...]", "[\"ab\"...]", "[hide([1, 2])...]", "[hide((1, 2))..., 3]",
    "collect_same(1, 2, 3)", "collect_same(\"a\")", "double([1, 2])", "double(String[])", "double([(1, 2)])", "copy_same([\"a\"])", "copy_same(String[])", "nest([1], [[2]])", "nest([1], (5,))",
    "collect_in_order(2)", "collect_in_order(\"a\")", "add_later([1, 2])"]
const LIST_ARRAY_VALUES = [
    "measure_all(Box(1), Ring(2))", "measure_all()", "measure_all(Box(1), 5)", "add_box(Box(1), Box(2))", "add_box()", "add_box(Ring(1))", "change_item(Item(1), [Item(2)])",
    "find_number(2, 1, 2)", "find_number(3, 1, 2)", "find_place([1, 2, 1])", "pass_array([1, 2])", "length(Any[Vector{Vector{Int}}(undef, 2)...])", "length(Int[0, make_numbers(100000)...])",
    "copy_often(3000)"]

@testset "an array with the elements of a list" begin
    calls = [["show_array($call)" for call in LIST_ARRAY_CALLS]; ["string($call)" for call in LIST_ARRAY_VALUES]]
    @test find_call_differences(LIST_ARRAYS, calls) == []
end

@testset "an array with the two values of a pair" begin
    arrays = ["[(1 => 2)...]", "Any[(1 => \"a\")..., 3]", "[hide(1 => 2)..., 3]", "Int[0, (1 => 2)...]", "collect_all(1 => 2.5)", "gather((1 => 2)..., (3 => 4)...)"]
    text, runs = make_call_program(LIST_ARRAYS, ["show_array($array)" for array in arrays])
    @test find_differences(text, runs; known_text = PAIR_TEXT) == []
end

const LIST_ARRAY_ERRORS = [
    "return items[places...]" => "an index with the elements of a list, such as `items[places...]`, is not in the language yet",
    "return String[places...]" => "",
    "return [nothing...]" => "`...` needs a tuple, a pair, an array, a text, a character, a number or a value with an `iterate`, nothing gives Nothing",
    "return Int[\"a\", places...]" => "this array needs Int, the value gives String"]

@testset "the errors of an array with a list" begin
    for (body, expected) in LIST_ARRAY_ERRORS
        errors = find_errors(ask_about("$(LIST_ARRAYS)function get_part(items::Vector{Int}, places::Vector{Int})\n$body\nend\n"))
        @test (body, last.(errors)) == (body, expected == "" ? [] : [expected])
    end
end

@testset "the facts of a method with such an array say where its code takes memory" begin
    @test find_memory_differences(ask_about(LIST_ARRAYS)) == []
end
