# The types with type parameters: the rule of the subtypes, the layouts and the values, and the names for a type. Each rule is compared with stock Julia.

load_helpers("LanguageRun", "LanguageText", "TypeParameterComparison")

using Random: Xoshiro

@testset "the rule of the subtypes" begin
    @test compare_random_types(Xoshiro(1), 4000) == []
end

@testset "the test of the run process for a type that leaves a type parameter open" begin
    @test compare_random_tests(Xoshiro(1), 60, 60) == []
end

# ----------------------------------------------------------------------------------------------------------------------------------- the values

const VALUE_PROGRAM = TEXT_FUNCTIONS * TYPE_DEFINITIONS * """
    struct Node{T}
        value::T
        next::Union{Nothing,Node{T}}
    end
    struct Own{T}
        value::T
        function Own(value::Int)
            return new{Int}(value + 1)
        end
        function Own(value::String)
            return new{Any}(value)
        end
    end
    function find_sum(node::Node{Int})
        sum = 0
        current = node
        while true
            sum = sum + current.value
            next = current.next
            if next === nothing
                return sum
            end
            current = next
        end
    end
    function get_boxed(box::Cell)
        return box.value
    end
    function measure_box(box::Box)
        return "a box"
    end
    function measure_box(box::Box{Int})
        return "a box with a number"
    end
    function measure_box(box::Holder{Vector{Int}})
        return "a holder of numbers"
    end
    function measure_box(items::Vector{<:Item})
        return "items"
    end
    function measure_box(items::Vector)
        return "an array"
    end
    function measure_open(value)
        if value isa Box{Int}
            return make_number_text(value.value)
        elseif value isa Slot
            return "a slot"
        elseif value isa Holder{Vector{Int}}
            if value isa Shelf
                return make_number_text(length(value.values))
            end
            return "another holder"
        elseif value isa Holder
            return "a holder"
        end
        return "a value"
    end
    function show_values(text::String)
        slot = Slot{Int,String}(3, text)
        slot.first = slot.first + 4
        slot.second = join_texts([slot.second, text], "+")
        box = Box{Slot{Int,String}}(slot)
        box.value.first = box.value.first * 2
        return join_texts([slot.second, make_number_text(slot.first)], " ")
    end
    function show_nodes(text::String)
        node = Node{Int}(ncodeunits(text), nothing)
        for number in 1:4
            node = Node{Int}(number, node)
        end
        return make_number_text(find_sum(node))
    end
    function show_names(text::String)
        cell = Cell(text)
        row = Cell[]
        push!(row, cell)
        push!(row, Box{Any}(5))
        value = get_boxed(row[1])
        if value isa String && row isa Row
            return join_texts([value, make_number_text(length(row))], " ")
        end
        return "no text"
    end
    function show_own(text::String)
        other = Own(text).value
        if other isa String
            return join_texts([other, make_number_text(Own(4).value)], " ")
        end
        return ""
    end
    function show_selected(text::String)
        return join_texts([measure_box(Box{Int}(3)), measure_box(Box{String}(text)), measure_box(Shelf{Int}([1, 2])), measure_box([Label(1)]),
            measure_box([1, 2]), measure_box(Item[])], ", ")
    end
    function show_open(text::String)
        values = Any[]
        push!(values, Box{Int}(3))
        push!(values, Box{String}(text))
        push!(values, Slot{Int,Int}(3, 4))
        push!(values, Shelf{Int}([1, 2]))
        push!(values, Shelf{String}([text]))
        push!(values, Tray(Label(3)))
        push!(values, 5)
        texts = String[]
        for value in values
            push!(texts, measure_open(value))
        end
        return join_texts(texts, ", ")
    end
    function show_same(text::String)
        texts = String[]
        if Box{Int}(3) === Box{Int}(3)
            push!(texts, "same")
        end
        if typeof(Box{Int}(3)) === Box{Int}
            push!(texts, "type")
        end
        if Slot{Int,Int}(3, 4) === Slot{Int,Int}(3, 4)
            push!(texts, "never")
        end
        return join_texts(texts, ", ")
    end
    function throw_box(text::String)::String
        throw(Box{Vector{Int}}([ncodeunits(text)]))
    end
    function throw_slot(text::String)::String
        throw(Slot{Box{String},Union{Nothing,Label}}(Box{String}(text), nothing))
    end
    """

@testset "values of types with type parameters" begin
    names = ["show_values", "show_nodes", "show_names", "show_own", "show_selected", "show_open", "show_same", "throw_box", "throw_slot"]
    @test find_differences(VALUE_PROGRAM, [(name, text) for name in names for text in ("a", "text")]) == []
end

# ------------------------------------------------------------------------------------------------------------ the methods with type parameters

const METHOD_PROGRAM = TEXT_FUNCTIONS * TYPE_DEFINITIONS * """
    mutable struct Channel{T}
        values::Vector{T}
        count::Int
    end
    struct Pair{T,S}
        first::T
        second::S
    end
    struct Tree{T<:Union{Int,String}}
        value::T
        children::Vector{Tree{T}}
    end
    function get_largest(items::Vector{T}) where {T}
        largest = items[1]
        for place in 2:length(items)
            if largest < items[place]
                largest = items[place]
            end
        end
        return largest
    end
    function put!(channel::Channel{T}, value) where {T}
        push!(channel.values, value::T)
        channel.count = channel.count + 1
        return channel
    end
    function take!(channel::Channel{T})::T where {T}
        value = channel.values[channel.count]
        channel.count = channel.count - 1
        return value
    end
    function make_channel(first::T, second::T) where {T}
        channel = Channel{T}(T[], 0)
        put!(channel, first)
        return put!(channel, second)
    end
    function make_list(value::T, count::Int = 2) where {T}
        values = T[]
        for place in 1:count
            push!(values, value)
        end
        return values
    end
    function find_pair(value::T, other::S) where {T,S}
        return Pair(value, other)
    end
    function turn(pair::Pair{T,S}) where {T,S}
        return Pair{S,T}(pair.second, pair.first)
    end
    function make_text(value::Int)
        return make_number_text(value)
    end
    function make_text(value::String)
        return value
    end
    function make_text(values::Vector{T}) where {T}
        texts = String[]
        for value in values
            push!(texts, make_text(value))
        end
        return join_texts(["[", join_texts(texts, " "), "]"], "")
    end
    function make_text(pair::Pair{T,S}) where {T,S}
        return join_texts([make_text(pair.first), make_text(pair.second)], "=")
    end
    function make_text(box::Box{T}) where {T<:Item}
        return "an item"
    end
    function make_text(box::Box{T}) where {T}
        return make_text(box.value)
    end
    function make_text(value)
        return "a value"
    end
    function draw(value::T; times::Int = 2, other::T = value) where {T}
        values = make_list(value, times)
        push!(values, other)
        return make_text(values)
    end
    function apply(compute, value::T)::T where {T}
        return compute(value)::T
    end
    function make_changer(value::T) where {T}
        kept = [value]
        return (other::T) -> begin
            push!(kept, other)
            return kept
        end
    end
    function find_place(values::Vector{T}, value::T, place::Int)::Int where {T}
        if place > length(values)
            return 0
        elseif values[place] == value
            return place
        end
        return find_place(values, value, place + 1)
    end
    function is_type(value::T, other) where {T}
        return other isa T
    end
    function is_int(value::T) where {T}
        return T === Int
    end
    function count_nodes(tree::Tree{T})::Int where {T}
        count = 1
        for child in tree.children
            count = count + count_nodes(child)
        end
        return count
    end
    function fill_empty(value::Union{Nothing,T}, other::T) where {T}
        if value === nothing
            return other
        end
        return value
    end
    function Base.length(box::Box{T}) where {T}
        return 1
    end
    function Base.:(==)(a::Pair{T,S}, b::Pair{T,S}) where {T,S}
        return a.first == b.first
    end
    function show_largest(text::String)
        return join_texts([make_text(get_largest([3, ncodeunits(text), 2])), make_text(get_largest([2]))], " ")
    end
    function show_channel(text::String)
        channel = make_channel(text, "b")
        numbers = make_channel(1, 2)
        put!(numbers, ncodeunits(text))
        return join_texts([take!(channel), take!(channel), make_text(take!(numbers) + take!(numbers))], " ")
    end
    function show_lists(text::String)
        return join_texts([make_text(make_list(text)), make_text(make_list(3, 4)), make_text(make_list([1, 2]))], " ")
    end
    function show_pairs(text::String)
        pair = find_pair(text, 5)
        other = turn(turn(find_pair(pair, [1])))
        return join_texts([make_text(pair), make_text(turn(pair)), make_text(other)], " ")
    end
    function show_boxes(text::String)
        return join_texts([make_text(Box(text)), make_text(Box(3)), make_text(Box(Label(3))), make_text(Box(Box(4))), make_text(Label(3)),
            make_text(length(Box(3)))], " ")
    end
    function show_keywords(text::String)
        return join_texts([draw(text), draw(text; times = 3), draw(1, other = 5), draw(1; other = 4, times = 1)], " ")
    end
    function show_closures(text::String)
        change = make_changer(text)
        change("b")
        return join_texts([make_text(change("c")), make_text(apply((x::Int) -> x + 1, 4)), apply((x::String) -> join_texts([x, x], ""), text)], " ")
    end
    function show_places(text::String)
        return join_texts([make_text(find_place(["a", text, "b"], text, 1)), make_text(find_place([1, 2, 3], 3, 1)), make_text(find_place([1], 3, 1))], " ")
    end
    function show_tests(text::String)
        texts = String[]
        if is_type(text, text)
            push!(texts, "text")
        end
        if is_type(1, text)
            push!(texts, "wrong")
        end
        if is_int(1)
            push!(texts, "int")
        end
        if is_int(text)
            push!(texts, "wrong")
        end
        if Pair(1, text) == Pair(1, "other")
            push!(texts, "same")
        end
        if Pair(1, text) != Pair(2, text)
            push!(texts, "different")
        end
        return join_texts(texts, " ")
    end
    function show_tree(text::String)
        leaf = Tree(text, Tree{String}[])
        tree = Tree("top", [leaf, Tree("inner", [leaf, leaf])])
        return join_texts([make_text(count_nodes(tree)), fill_empty(nothing, text), fill_empty(text, "b"), make_text(fill_empty(3, 4))], " ")
    end
    function throw_exact(text::String)::String
        throw(find_pair([text], Box(3)))
    end
    function throw_place(text::String)::String
        return make_text(get_largest(Int[]))
    end
    """

# Methods of types in braces: with the braces of the struct, with fewer types, with a written type, with a keyword and a default value, as an inner method, for a
# type with a name of Julia, and called with a type parameter in the braces.
const MADE_PROGRAM = TEXT_FUNCTIONS * """
abstract type Item
end
struct Label <: Item
    size::Int
end
struct Box{T}
    value::T
end
mutable struct Channel{T}
    values::Vector{T}
    size::Int
    sent::Int
end
struct Kept{T}
    value::T
    count::Int
    function Kept{T}(value) where {T}
        return new(value::T, 1)
    end
    function Kept{T}(value, count::Int) where {T}
        return new{T}(value::T, count * 2)
    end
    function Kept(value::T) where {T}
        return new{T}(value, 7)
    end
end
struct Entry{K,V}
    key::K
    value::V
end
struct Tagged{T<:Item}
    item::T
    tag::String
end
struct Two{A,B}
    first::A
    second::B
end
const IntBox = Box{Int}
function Channel{T}(size::Int) where {T}
    return Channel{T}(T[], size, 0)
end
function Channel{T}(first::T, others::Vector{T}; size::Int = 9) where {T}
    channel = Channel{T}(size)
    put!(channel, first)
    for other in others
        put!(channel, other)
    end
    return channel
end
function put!(channel::Channel{T}, value::T) where {T}
    push!(channel.values, value)
    channel.sent = channel.sent + 1
    return value
end
function take!(channel::Channel{T})::T where {T}
    value = channel.values[1]
    kept = T[]
    for place in 2:length(channel.values)
        push!(kept, channel.values[place])
    end
    channel.values = kept
    return value
end
function Box{T}(value::Int, count::Int) where {T}
    return Box{T}(T(value + count))
end
function Box{T}(value::T, other::T) where {T}
    return Box{T}(other)
end
function Box{Int}(text::String)
    return Box{Int}(ncodeunits(text))
end
function Box{Box{T}}(value::T, other::String) where {T}
    return Box{Box{T}}(Box{T}(value))
end
function Box{T}() where {T<:Item}
    return Box{T}(T(4))
end
function Box(value::Int, other::Int)
    return Box{Float64}(value, other)
end
function Entry{K,V}(key::K) where {K,V}
    return Entry{K,V}(key, V(0))
end
function Entry{K,Int}(key::K, value::String) where {K}
    return Entry{K,Int}(key, ncodeunits(value))
end
function Tagged{T}(item::T, count::Int = 2) where {T<:Item}
    return Tagged{T}(item, make_text(count))
end
function make_text(value::Int)
    return make_number_text(value)
end
function make_text(value::String)
    return value
end
function make_text(value::Float64)
    if value == 7.0
        return "7.0"
    elseif value == 0.0
        return "0.0"
    end
    return "a number"
end
function make_text(value::Label)
    return join_texts(["label ", make_text(value.size)], "")
end
function make_text(box::Box{T}) where {T}
    return join_texts(["(", make_text(box.value), ")"], "")
end
function make_text(kept::Kept{T}) where {T}
    return join_texts([make_text(kept.value), make_text(kept.count)], "*")
end
function make_text(entry::Entry{K,V}) where {K,V}
    return join_texts([make_text(entry.key), make_text(entry.value)], "=")
end
function convert_number(value::Int, sample::T) where {T}
    return T(value)
end
function wrap_again(value::T) where {T}
    return Box{Box{T}}(value, "again")
end
function Two{A}(first::A) where {A}
    return Two{A,Int}(first, 3)
end
function Two{A}(first::A, second::B) where {A,B}
    return Two{A,B}(first, second)
end
function Two{Int}(first::String)
    return Two{Int}(ncodeunits(first))
end
function Two{A}(first::Box{A}; count::Int = 2) where {A}
    return Two{A}(first.value, count)
end
function Two{A,B}(first::A) where {A,B<:Box}
    return Two{A,B}(first, B(first))
end
function make_text(value::Two{A,B}) where {A,B}
    return join_texts([make_text(value.first), make_text(value.second)], "-")
end
function show_channel(text::String)
    channel = Channel{String}(3)
    put!(channel, text)
    put!(channel, "b")
    first = take!(channel)
    numbers = Channel{Int}(ncodeunits(text))
    put!(numbers, 4)
    return join_texts([first, take!(channel), make_text(take!(numbers)), make_text(numbers.size), make_text(numbers.sent)], " ")
end
function show_channel_values(text::String)
    channel = Channel{Label}(Label(3), [Label(4), Label(ncodeunits(text))]; size = 2)
    other = Channel{Label}(Label(3), [Label(4)])
    return join_texts([make_text(take!(channel)), make_text(take!(channel)), make_text(take!(channel)), make_text(channel.size), make_text(other.size)], " ")
end
function show_boxes(text::String)
    return join_texts([make_text(Box{Float64}(3, 4)), make_text(Box{String}(text, "b")), make_text(Box{Int}(text)), make_text(IntBox("abcd")), make_text(IntBox(5)),
        make_text(wrap_again(text)), make_text(Box{Label}()), make_text(Box(3, 4)), make_text(Box(text)), make_text(Box{Float64}(0))], " ")
end
function show_kept(text::String)
    return join_texts([make_text(Kept{Int}(3)), make_text(Kept{String}(text, 4)), make_text(Kept(text)), make_text(Kept{Float64}(7.0))], " ")
end
function show_entries(text::String)
    return join_texts([make_text(Entry{String,Int}(text)), make_text(Entry{Int,Float64}(3)), make_text(Entry{String,Int}(text, "abc")), make_text(Entry{Int,String}(4, text)),
        make_text(Entry(text, 3))], " ")
end
function show_tags(text::String)
    return join_texts([Tagged{Label}(Label(3)).tag, Tagged{Label}(Label(3), 5).tag, Tagged{Label}(Label(3), text).tag, Tagged(Label(3), text).tag], " ")
end
function show_numbers(text::String)
    return join_texts([make_text(convert_number(0, 7.0)), make_text(convert_number(3, 4)), make_text(convert_number(3, Label(4)))], " ")
end
function show_two(text::String)
    return join_texts([make_text(Two{Int}(4)), make_text(Two{Int}(text)), make_text(Two{String}(text)), make_text(Two{String}(text, 5)), make_text(Two{String}(Box(text))),
        make_text(Two{String}(Box(text); count = 7)), make_text(Two{String,Box{String}}(text))], " ")
end
"""

@testset "methods with type parameters" begin
    @test compare_random_selections(Xoshiro(1), 300)[1] == []
    @test compare_run_selections(Xoshiro(1), 60)[1] == []
    @test compare_made_types(Xoshiro(1), 60)[1] == []
    differences, equal_count = compare_equal_methods(Xoshiro(1), 300)
    @test differences == []
    @test equal_count > 10
    @test compare_random_constructors(Xoshiro(1), 150)[1] == []
    names = ["show_largest", "show_channel", "show_lists", "show_pairs", "show_boxes", "show_keywords", "show_closures", "show_places", "show_tests", "show_tree",
             "throw_exact", "throw_place"]
    @test find_differences(METHOD_PROGRAM, [(name, text) for name in names for text in ("a", "text")]) == []
end

# The check of a method with a type parameter does not know the type of a value that never comes. The run stops at the call, as in stock Julia.
@testset "a use of the value of a call that never comes back" begin
    uses = ["count = stop_here(size).size", "stop_here(size).size = 2", "count = stop_here(size)[1]", "count = getfield(stop_here(size), :size)", "first, count = stop_here(size)",
            "for item in stop_here(size)\n            count = item\n        end", "count = stop_here(size)", "get_size = () -> stop_here(size).size\n        count = get_size()",
            "return stop_here(size)"]
    program = TEXT_FUNCTIONS * """
        function stop_here(size::Int)
            size > 0 || error("no size")
            size isa Int && throw(ErrorException("no item"))
            return size
        end
        """ * join("""
        function use_$index(size::Int, value::T) where {T}
            count = size
            if size > 3
                $use
            end
            return count
        end
        function run_$index(text::String)
            return make_number_text(use_$index(ncodeunits(text), text))
        end
        """ for (index, use) in enumerate(uses))
    @test find_differences(program, [("run_$index", text) for index in eachindex(uses) for text in ("a", "text")]) == []
end

@testset "methods of types in braces" begin
    names = [found[1] for found in eachmatch(r"function (show_\w+)", MADE_PROGRAM)]
    @test length(names) == 8
    @test find_differences(MADE_PROGRAM, [(name, text) for name in names for text in ("a", "text")]) == []
end

# Two methods accept the same values and still have an order, because the limit of a struct is a part of `Amount`, and not of `Amount{<:Number}`.
@testset "the limit of a struct is a part of a type in the order of two methods" begin
    differences, order_count = compare_method_orders(LIMIT_HEADS)
    @test differences == []
    @test order_count > 200
end

# The value for `T` in `f(::T, ::Int) where {T<:Vector}` has one exact type, so it fits `Vector{S}`.
@testset "the limit of a type parameter leaves a part open in the order of two methods" begin
    differences, order_count = compare_method_orders(OPEN_LIMIT_HEADS)
    @test differences == []
    @test order_count > 60
end

# The type `Vector` can stand for `S` in `f(::Type{<:S}) where {T,S<:Vector{T}}`, and it is below no `Vector{T}`. So `f(::Type{<:Vector})` takes a call that this method does not take.
@testset "the limit of a type parameter in braces leaves no part open in the order of two methods" begin
    differences, order_count = compare_method_orders(BRACES_LIMIT_HEADS)
    @test differences == []
    @test order_count > 150
end

# Without a winner here, an open call throws a `MethodError` only when each of the two methods surely does not win in stock Julia.
@testset "a method that surely does not win against another one does not win in Julia" begin
    differences, sure_count, winner_count = compare_sure_losses(Xoshiro(1), 100)
    @test differences == []
    @test sure_count > 1000 && winner_count > 100
end

# The names of the types say for most pairs of methods that no call fits both, so the compiler looks at the other pairs only.
@testset "two methods that are apart have no common call" begin
    differences, pair_count, apart_count, separate_count = compare_apart_methods(Xoshiro(3), 200)
    @test differences == []
    @test 1000 < apart_count < separate_count < pair_count
end

# Such a method takes calls with different numbers of values, so the names of its types say nothing about another method.
@testset "a method with a part that repeats stands beside methods with other numbers of arguments" begin
    text = TYPE_DEFINITIONS * """
        function hide(value)::Any
            return value
        end
        function name_method(a::Int, b::String...)
            return "a number and texts"
        end
        function name_method(a::Label, b::Item)
            return "a label and an item"
        end
        function name_method(a::Image...)
            return "images"
        end
        function name_method(a::String)
            return "a text"
        end
        function name_method(a::Label)
            return "a label"
        end
        function name_method(a::Item, b::Image)
            return "an item and an image"
        end
        function name_all(text::String)
            label = Label(1)
            image = Image(text)
            return string(name_method(hide(1)), ", ", name_method(hide(1), hide("a")), ", ", name_method(hide(label), hide(label)), ", ", name_method(hide(image), hide(image)), ", ", name_method(hide("a")),
                          ", ", name_method(hide(label)), ", ", name_method(hide(image)))
        end
        """
    answer = only(run_calls(compile_program(text), ["name_all" => "a"]))
    @test answer.text == Base.invokelatest(getglobal(define_in_julia(text), :name_all), "a")
end

# The type parameter `K` names the types of two arguments, so some calls of the first method do not fit the second one. Julia compares each argument alone, and the first method wins.
@testset "a method wins when its type at each place is the same or below" begin
    text = """
        function hide(value)::Any
            return value
        end
        struct Entry{K,V}
            key::K
            value::V
        end
        struct Keeper{K,V}
            entries::Vector{Entry{K,V}}
        end
        function set_value(keeper::Keeper{String,V}, value, key::AbstractString) where {V}
            return string("text ", key)
        end
        function set_value(keeper::Keeper{K,V}, value, key::K) where {K,V}
            return string("key ", key)
        end
        function set_all(text::String)
            texts = Keeper{String,Any}(Entry{String,Any}[])
            numbers = Keeper{Int,Any}(Entry{Int,Any}[])
            return string(set_value(texts, 1, text), ", ", set_value(numbers, 1, 2), ", ", set_value(hide(texts), hide(1), hide(text)), ", ", set_value(hide(numbers), 1, hide(2)))
        end
        """
    answer = only(run_calls(compile_program(text), ["set_all" => "a"]))
    @test answer.text == Base.invokelatest(getglobal(define_in_julia(text), :set_all), "a")
end

"Draws the two heads in turn."
function make_two_heads(heads)
    drawn = 0
    return function (_, name, _)
        drawn += 1
        return replace(heads[mod1(drawn, 2)], "f(" => "$name("; count = 1)
    end
end

"The differences from Julia for two methods, and how many of the two win against the other one."
compare_two_heads(heads) = compare_winners(Xoshiro(1), 1, make_two_heads(heads))

# In the first pair, a call with a `UInt8` fits only the first method, and its type at each place is below. In the second pair, `T` without a limit is below `Any` in Julia. In the third pair, the type at each
# place is below an open union, which decides nothing in Julia. In the last two pairs, the type parameter with two places wins at one place, inside of a tuple or as a limit, so none of the two methods wins.
@testset "the place where a type parameter names two arguments decides as in Julia" begin
    pairs = [("f(::Slot{Int,S}, ::Integer) where {S}", "f(::Slot{T,S}, ::T) where {T,S}") => 1,
             ("f(::Any, ::Int)", "f(::T, ::T) where {T}") => 0,
             ("f(::Vector{<:T}, ::Vector{<:T}) where {T<:Int}", "f(::Vector{S}, ::Vector{S}) where {S<:Union{Int,String}}") => 0,
             ("f(::Vector{Int}, ::Tuple{T}) where {T}", "f(::Vector{T}, ::Tuple{T}) where {T}") => 0,
             ("f(::Vector, ::Vector, ::Vector)", "f(::T, ::Vector{<:T}, ::T) where {T}") => 0,
             # Two types with one name, and an open union in the braces of one of them.
             ("f(::Vector{Union{Missing,T}}, ::Item...) where {T}", "f(::Vector, ::Int...)") => 0,
             ("f(::Vector{Vector{T}}, ::AbstractVector...) where {T<:Integer}", "f(::Vector{<:S}, ::Int...) where {T<:Integer,S<:Union{Nothing,Vector{T}}}") => 0,
             ("f(::Box{T}, ::Int...) where {T<:Item}", "f(::Box{T}, ::Box{Int}...) where {T<:Union{Nothing,Item}}") => 0,
             ("f(::Box{T}, ::Int...) where {T<:Item}", "f(::Box{T}, ::Int) where {T<:Union{Nothing,Item}}") => 0,
             ("f(::Box{T}, ::Int...) where {T<:Item}", "f(::Box{T}, ::Int) where {T}") => 1,
             ("f(::Box{T}, ::Int...) where {T<:Union{Int,String}}", "f(::Box, ::Int)") => 1,
             ("f(::Box{Int}, ::Int...)", "f(::Box{T}, ::Int) where {T<:Union{Int,String}}") => 1]
    for (heads, winner_count) in pairs
        differences, order_count = compare_two_heads(heads)
        @test differences == []
        @test order_count == winner_count
    end
end

# In Julia, a member below another member is no member of the union, when none of the two names a type parameter. So `Union{Box{Int},Holder{Int}}` is `Holder{Int}`, which does not win against `Box`.
@testset "a union wins against a type only with a member that is below no other member" begin
    pairs = [("f(::Union{AbstractVector{<:Item},Tuple{Item,Vararg{Item}}})", "f(::AbstractVector{T}) where {T}") => 1,
             ("f(::Union{Box{Int},Holder{String}})", "f(::Holder{<:T}) where {T}") => 1,
             ("f(::Union{AbstractVector{<:Item},Tuple{Item,Vararg{Item}}})", "f(::A) where {A<:AbstractVector}") => 1,
             ("f(::typeof(vcat), ::Union{AbstractVector{<:Item},Tuple{Item,Vararg{Item}}})", "f(::F, ::A) where {F,A<:AbstractVector}") => 1,
             ("f(::Union{Box{<:Item},Nothing})", "f(::A) where {A<:Box{<:Union{Int,Item}}}") => 0,
             ("f(::Union{Box{Int},Holder{Int}})", "f(::A) where {A<:Box}") => 0,
             ("f(::Union{Box{Label},Holder{Int}})", "f(::Box)") => 1,
             ("f(::Union{Box{Int},Holder{Int}})", "f(::Box)") => 0,
             ("f(::Union{Holder{T},Box{T},Label}) where {T<:Item}", "f(::Box)") => 1,
             ("f(::Union{Box{Int},Holder{<:Integer}})", "f(::Holder{<:T}) where {T<:Union{Int,String}}") => 0,
             ("f(::Union{Vector{Int},AbstractVector{Int}})", "f(::Vector{T}) where {T}") => 0,
             ("f(::Union{NamedHolder{T,Int},Label}) where {T}", "f(::NamedHolder{T,T}) where {T}") => 0,
             ("f(::Union{Nothing,Box{T}}) where {T<:Item}", "f(::Box{T}) where {T<:Union{Int,Item}}") => 0,
             ("f(::Union{Nothing,Box{T}}) where {T<:Item}", "f(::Box{T}) where {T}") => 1,
             ("f(::Union{Box{<:Item},Nothing})", "f(::Box{<:Union{Int,Item}})") => 0,
             ("f(::Union{Box{<:Item},Nothing})", "f(::Box{T}) where {T<:Union{Int,Item}}") => 0,
             ("f(::Box{<:Item}, ::Int...)", "f(::Box{T}, ::Box{Int}...) where {T<:Union{Nothing,Item}}") => 0,
             ("f(::Box{<:Item}, ::Int...)", "f(::Box{<:Union{Nothing,Item}}, ::Box{Int}...)") => 0,
             # A member has the name of the other type, and what stands in the braces decides.
             ("f(::Union{AbstractVector,Vector{String}})", "f(::AbstractArray{String})") => 1,
             ("f(::Union{AbstractVector{Int},Nothing})", "f(::AbstractArray{String})") => 0,
             ("f(::Union{Holder{<:Union{Int,String}},Holder{Int}})", "f(::Holder{<:Integer})") => 1,
             ("f(::Union{Holder{<:Integer},Holder{Int}})", "f(::Holder{<:Union{Int,String}})") => 0,
             ("f(::Union{Holder{<:Item},Holder{Label}})", "f(::Holder{<:Union{Label,Int}})") => 0,
             ("f(::Box{Label}, ::AbstractVector{<:Item}...)", "f(::Box{<:Item}, ::AbstractArray{String}...)") => 1,
             ("f(::Union{Box{<:Item},Box{Label}}, ::AbstractVector{Int}...)", "f(::Box, ::AbstractVector{<:Item}...)") => 1,
             ("f(::Holder{Int}, ::Box{<:Item}...)", "f(::Holder, ::Union{Box{Int},Nothing}...)") => 1,
             ("f(::Box{Label}, ::Holder{<:Integer}...)", "f(::Box, ::Holder{<:Union{Int,String}}...)") => 0,
             ("f(::Box{Int}, ::AbstractVector{<:Union{Int,Item}}...)", "f(::Box, ::AbstractVector{<:Item}...)") => 1,
             ("f(::Union{Vector{Int},AbstractArray{String}})", "f(::Vector)") => 1,
             ("f(::Union{Box{Label},Holder{<:Item}}...)", "f(::Holder{<:Union{Int,Item}})") => 0]
    for (heads, winner_count) in pairs
        differences, order_count = compare_two_heads(heads)
        @test differences == []
        @test (heads, order_count) == (heads, winner_count)
    end
end

# Each of the two unions at the last place has a member that is preferred to one of the other union, so this place gives no order, and the place before decides.
@testset "a method with a union at a place that repeats does not surely lose when each union has a preferred member" begin
    for heads in (("f(::Union{Vector{String},Box{Int}}, ::Union{AbstractArray{String},Holder{<:Integer},Vector{Int}}...)", "f(::Union{Holder,Track,AbstractArray{String}}, ::Union{Holder{Int},AbstractArray{String}}...)"),
                  ("f(::Int, ::Union{Track,Box,Holder{Int}}...)", "f(::Integer, ::Union{Box,Holder{Int}}...)"))
        @test first(compare_sure_losses(Xoshiro(1), 1; make_head = make_two_heads(heads))) == []
    end
end

# Julia runs the method with `Box` for both calls, because the name `Box` is below `Holder`. Here, two types whose braces accept different types have no order, so the call is refused and no method runs silently.
@testset "a call that fits two methods which have an order in Julia only by their names is refused" begin
    for type in ("Union{Box{Int},Holder{Int}}", "Holder{Int}")
        text = """
            abstract type Holder{T} end
            struct Box{T} <: Holder{T}
                value::T
            end
            function f(::$type)
                return 1
            end
            function f(::Box)
                return 2
            end
            function call_box()
                return f(Box(1))
            end
            """
        message = "the call f(Box{Int}) fits f(Box) and f($type), and none of them accepts fewer types; write a method for f(Box{Int}), or make one of them narrower"
        @test last.(find_errors(ask_about(text))) == [message]
        @test Base.invokelatest(getglobal(define_in_julia(text), :call_box)) == 2
    end
end

# A type parameter with two places takes a type such as `Box{S}` only when its limit accepts more types than `Box`.
@testset "the method that wins in the compiler wins in Julia" begin
    for (seed, count, make_head, least_count) in ((1, 100, make_repeated_head, 500), (2, 50, make_random_method, 10), (3, 100, make_union_head, 500), (4, 60, make_list_head, 300), (5, 60, make_limited_head, 300),
                                                  (6, 60, make_open_union_head, 300))
        differences, order_count = compare_winners(Xoshiro(seed), count, make_head)
        @test differences == []
        @test order_count > least_count
    end
    # Each program has some constructors only, because all of them belong to one struct.
    found = [compare_winners(Xoshiro(seed), 5, make_list_constructor) for seed in 1:10]
    @test reduce(vcat, first.(found)) == []
    @test sum(last, found) > 200
    @test reduce(vcat, first(compare_sure_losses(Xoshiro(seed), 5; make_head = make_list_constructor)) for seed in 1:10) == []
    @test first(compare_sure_losses(Xoshiro(7), 40; make_head = make_open_union_head)) == []
end

# In Julia, the type in the braces is the place before the first value of a constructor. It decides nothing when two constructors make the same types.
@testset "a constructor of a type in braces for a list of values wins against one for each value" begin
    text = """
        struct Move
            size::Int
        end
        struct Table{K,V}
            names::Vector{K}
            kind::String
        end
        function Table{K,V}(moves::Move...) where {K,V}
            return Table{K,V}(K[], string(length(moves), " moves"))
        end
        function Table{K,V}(source) where {K,V}
            return Table{K,V}(K[], "a source")
        end
        function hide(value)::Any
            return value
        end
        function name_all(text::String)
            move = Move(1)
            return string(Table{Int,String}(move).kind, ", ", Table{Int,String}(text).kind, ", ", Table{Int,String}().kind, ", ", Table{Int,String}(move, move).kind, ", ",
                          Table{Int,String}(hide(move)).kind, ", ", Table{Int,String}(hide(text)).kind, ", ", Table{Int,String}(hide(move), move).kind)
        end
        """
    answer = only(run_calls(compile_program(text), ["name_all" => "a"]))
    @test answer.text == Base.invokelatest(getglobal(define_in_julia(text), :name_all), "a")
end

# A call of `new` with types in braces names one type for each type parameter of the struct, and each type fits its limit.
@testset "the types in the braces of new fit the struct" begin
    has_no_parameters = "Box has no type parameters, so nothing stands in braces behind it"
    for (parameters, call, message) in (("", "new{T}(value)", has_no_parameters), ("", "new{Int}(value)", has_no_parameters), ("{S}", "new{T,T}(value)", "Box takes 1 type in its braces, and not 2"),
                                        ("{S,R}", "new{T}(value)", "`new` needs a type for each type parameter of Box, as in `new{T}(value)`"),
                                        ("{S<:Item}", "new{Int}(value)", "S of Box takes only a type below Item, and not Int"))
        text = "abstract type Item end\nstruct Box$parameters\n value::Int\n function Box(value::T) where {T}\n return $call\n end\nend"
        @test (call, find_errors(ask_about(text))) == (call, [("Box(Any)", 2, message)])
    end
    # The head of a method has the types for `new` without braces, and it has the error.
    for (parameters, head, name, message) in (("", "Box{Int}(value)", "Box{Int}(Any)", has_no_parameters), ("", "Box{T}(value) where {T}", "Box{#1}(Any)", has_no_parameters),
                                              ("{S<:Item}", "Box{Int}(value)", "Box{Int}(Any)", "S of Box takes only a type below Item, and not Int"))
        text = "abstract type Item end\nstruct Box$parameters\n value::Int\n function $head\n return new(1)\n end\nend"
        @test (head, find_errors(ask_about(text))) == (head, [(name, 1, message)])
    end
end

# The checker looks for the inner methods of a struct at each call of it, so it reads the text of a tree and makes no tree.
@testset "the text of a tree has a call of new when the tree has one" begin
    texts = ["function Box(value::T) where {T}\n return new{T}(value)\nend" => true, "function Box(size::Int)\n return new(size)\nend" => true,
             "function Box(size::Int)\n if size > 2\n  return Box(size - 1)\n end\n value = new()\n return value\nend" => true,
             "function newer(new_size::Int)\n return news(new_size)\nend" => false, "function run()\n return \"new\"\nend" => false, "function run()\n return renew(:new, 'n')\nend" => false,
             "struct Box\n new_size::Int\nend" => false]
    for (text, has_call) in texts
        program = CompilerInJulia.make_program()
        definition = only(CompilerInJulia.read_definitions(text, program.names).definitions)
        bytes = UInt8[]
        CompilerInJulia.append_tree!(bytes, program.names, definition.tree)
        @test (text, CompilerInJulia.has_call_of_new(String(bytes)), CompilerInJulia.calls_new(program.names, definition.tree)) == (text, has_call, has_call)
    end
end

# Each comparison of two types can ask for the type parameters of a struct, so the compiler reads them from the end of the text of the tree and reads no field.
@testset "the text of a tree has the type parameters of a struct at its end" begin
    fields = " first::Vector{Box{T,Int}}\n second::Union{Nothing,T}\n"
    texts = ["struct Box{T}\nend", "mutable struct Box{T,S}\n$(fields)end", "struct Box{T<:Union{Int,Vector{<:Item}},S<:Box{T}} <: Item{T}\n$(fields)end", "abstract type Box{T<:Tuple{Int,Vararg{Item}}} end",
             "abstract type Box{Key,Value} <: Item{Key} end"]
    for text in texts
        names = CompilerInJulia.make_names()
        definition = only(CompilerInJulia.read_definitions(text, names).definitions)
        write_tree(node) = (bytes = UInt8[]; CompilerInJulia.append_tree!(bytes, names, node); String(bytes))
        tree = write_tree(definition.tree)
        @test (text, CompilerInJulia.ends_with_type_parameters(tree)) == (text, true)
        list = CompilerInJulia.read_tree!(CompilerInJulia.TextReader(tree, CompilerInJulia.find_type_parameter_list(tree)), names)
        @test (text, write_tree.(list.children)) == (text, write_tree.(CompilerInJulia.get_type_parameters(definition.tree)))
    end
end
