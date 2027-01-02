# The functions of the library that order, join and change lists: `sort`, `sortperm`, `searchsortedfirst`, `cmp`, `insert!`, `deleteat!`, `vcat`, `unique`, `only`, `foldl`, `foldr`, `reduce`, `maximum`,
# `count`, `filter`, `ntuple`, and the short forms `!test`, `f ∘ g` and `<(x)`, the order of tuples, texts, symbols and lists, and `min` and `max` of values with an order. Each function gets random calls with known and with open types, and stock Julia runs the same program with its own functions.

load_helpers("SmallFunctionUse")

const EDIT_PROGRAM = """
    mutable struct Item
        name::String
        size::Int
    end
    function make_float(number::Int)::Float64
        number == 9 && return NaN
        number == 8 && return -0.0
        number == 7 && return 0.0
        return number / 4
    end
    function make_mixed(number::Int)::Any
        number % 2 == 0 && return number
        return make_float(number)
    end
    function is_large(number)::Bool
        return number > 3
    end
    function make_word(number::Int, rest::String)::String
        if number == 5
            return ""
        end
        return string(number, rest)
    end
    function find_earlier(a, b)
        if b === nothing
            return a
        elseif a === nothing
            return b
        end
        return min(a, b)
    end
    function write_number(number)::String
        return string("<", number)
    end
    function take_away(first, second)
        return first - 2 * second
    end
    function show_items(items)::String
        parts = String[]
        for item in items
            push!(parts, item.name)
        end
        return join_texts(parts, " ")
    end
    # The result of a call that changes an array, and the array after it, also when the call throws.
    function try_change(items, call::F)::String where {F}
        copied = copy(items)
        result = try_call(() -> call(copied))
        return string(result, " ", copied)
    end
    function order(values::Vector{SubString{String}})::Vector{String}
        numbers = Int[]
        for value in values
            ncodeunits(value) == 0 || push!(numbers, read_number(value))
        end
        other = pop!(numbers)
        place = pop!(numbers)
        floats = Float64[]
        mixed = Any[]
        flags = Bool[]
        items = Item[]
        words = String[]
        for index in 1:length(numbers)
            number = numbers[index]
            push!(floats, make_float(number))
            push!(mixed, make_mixed(number))
            push!(flags, number > 4)
            push!(items, Item(string(number, "/", index), number))
            push!(words, string(number, "x"))
        end
        sorted = sort(numbers)
        texts = String[]
        for call in [() -> sort(floats), () -> sort(numbers; rev = true), () -> sort(open_value(mixed)), () -> show_items(sort(items; by = item -> item.size)), () -> show_items(sort(items; by = item -> item.size, rev = true)),
                     () -> show_items(sort(items; lt = (a, b) -> a.size > b.size)), () -> sort(place:other), () -> sort(words), () -> sortperm(floats), () -> sortperm(numbers; rev = true), () -> sortperm(open_value(mixed)),
                     () -> sortperm(items; by = item -> item.size), () -> sortperm(1:length(items); by = index -> items[index].size, lt = (a, b) -> a < b, rev = true), () -> issorted(numbers), () -> issorted(sorted), () -> issorted(floats; rev = true),
                     () -> issorted(items; by = item -> item.size), () -> searchsortedfirst(sorted, place), () -> searchsortedlast(sorted, place), () -> searchsortedfirst(numbers, place), () -> searchsortedlast(floats, make_float(abs(place % 10))),
                     () -> searchsortedfirst(sort(numbers; rev = true), place; rev = true), () -> searchsortedlast(sorted, place; by = number -> number ÷ 2), () -> searchsortedfirst(sorted, place; lt = (a, b) -> a < b),
                     () -> searchsortedfirst(open_value(sorted), open_value(place)), () -> cmp(place, other), () -> cmp(floats[1], floats[2]), () -> cmp(words[1], words[2]), () -> cmp(SubString(words[1], 1), words[2]),
                     () -> cmp(open_value(mixed[1]), open_value(mixed[2]))]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_orders(text::String)
        return join_calls(order, text)
    end

    function edit(values::Vector{SubString{String}})::Vector{String}
        numbers = Int[]
        for value in values
            ncodeunits(value) == 0 || push!(numbers, read_number(value))
        end
        other = pop!(numbers)
        place = pop!(numbers)
        floats = Float64[]
        mixed = Any[]
        flags = Bool[]
        for number in numbers
            push!(floats, make_float(number))
            push!(mixed, make_mixed(number))
            push!(flags, number > 4)
        end
        texts = [try_change(numbers, list -> insert!(list, place, other)), try_change(floats, list -> insert!(list, place, other)), try_change(mixed, list -> insert!(list, place, "a")), try_change(numbers, list -> insert!(list, 1, 0.5)),
                 try_change(open_value(mixed), list -> insert!(list, open_value(place), open_value(other))), try_change(numbers, list -> deleteat!(list, place)), try_change(mixed, list -> deleteat!(list, 1)),
                 try_change(numbers, list -> deleteat!(list, place:other)), try_change(open_value(mixed), list -> deleteat!(list, open_value(1:place))), try_change(floats, list -> deleteat!(list, [1, place, other])),
                 try_change(floats, list -> deleteat!(list, sort!([place, other]))), try_change(numbers, list -> deleteat!(list, 1:2:other)), try_change(numbers, list -> deleteat!(list, flags)), try_change(numbers, list -> popat!(list, place)),
                 try_change(numbers, list -> popat!(list, place, nothing)), try_change(open_value(mixed), list -> popat!(list, open_value(other), "none")), try_change(numbers, list -> reverse!(list)), try_change(mixed, list -> reverse!(list)),
                 try_change(floats, list -> fill!(list, other)), try_change(mixed, list -> fill!(list, "b")), try_change(numbers, list -> fill!(list, 0.5)), try_change(numbers, list -> unique!(list)), try_change(floats, list -> unique!(list)),
                 try_change(open_value(mixed), list -> unique!(list))]
        for call in [() -> unique(numbers), () -> unique(floats), () -> unique(open_value(mixed)), () -> unique(place:other), () -> unique(number -> number % 3, numbers), () -> unique(make_mixed, numbers), () -> only(numbers), () -> only(numbers[1:1]),
                     () -> only(place:other), () -> only(open_value(mixed)), () -> only((place,)), () -> only((place, other)), () -> vcat(numbers, numbers), () -> vcat(numbers, place), () -> vcat(0.5, floats[1:0], 0.5), () -> vcat(other, numbers),
                     () -> vcat(mixed, numbers), () -> vcat(floats, mixed), () -> vcat(mixed, place), () -> vcat("a", mixed), () -> vcat(mixed, Any[place], "a"), () -> vcat(place:other, numbers), 
                     () -> vcat(numbers, numbers, place, numbers), () -> vcat(open_value(mixed), open_value(mixed)), () -> ones(place), () -> ones(Int, place), () -> typeof(vcat(mixed, numbers)), () -> typeof(vcat(numbers, numbers))]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_edits(text::String)
        return join_calls(edit, text)
    end

    function join_items(values::Vector{SubString{String}})::Vector{String}
        numbers = Int[]
        for value in values
            ncodeunits(value) == 0 || push!(numbers, read_number(value))
        end
        other = pop!(numbers)
        place = pop!(numbers)
        floats = Float64[]
        mixed = Any[]
        flags = Bool[]
        words = String[]
        for number in numbers
            push!(floats, make_float(number))
            push!(mixed, make_mixed(number))
            push!(flags, number > 4)
            push!(words, make_word(number, string("É", place)))
        end
        text = join_texts(words, ",")
        texts = String[]
        for call in [() -> foldl(take_away, numbers), () -> foldl(take_away, floats; init = place), () -> foldl((text, number) -> string(text, number), mixed; init = ""), () -> foldl(take_away, (numbers..., 1)), () -> foldr(take_away, numbers),
                     () -> foldr(take_away, open_value(mixed); init = 1), () -> foldr((number, text) -> string(number, "(", text, ")"), numbers; init = nothing), () -> foldr((number, rest) -> number => rest, numbers; init = "end"), () -> foldr(take_away, 1:place),
                     () -> reduce(take_away, numbers), () -> reduce(take_away, floats; init = 1), () -> reduce(max, numbers), () -> reduce(vcat, [numbers, [place], numbers]), () -> reduce(vcat, [numbers, [place]]; init = Int[]),
                     () -> reduce(vcat, Any[mixed, numbers]), () -> reduce(take_away, (numbers..., 2)), () -> reduce(find_earlier, Any[nothing, place, other]; init = nothing),
                     () -> maximum(numbers), () -> maximum(floats), () -> maximum(place:other), () -> maximum((floats..., 1.0)), () -> maximum(make_float, numbers), () -> maximum(number -> -number, numbers; init = 0),
                     () -> maximum(make_float, open_value(numbers); init = 0.5), () -> count(is_large, numbers), () -> count(flags), () -> count(==(3), open_value(mixed)), () -> count(is_large, (place, other)), () -> count(==('É'), text),
                     () -> count(isdigit, SubString(text, 1)), () -> filter(is_large, numbers), () -> filter(is_large, open_value(mixed)), () -> filter(isodd, place:other), () -> filter(isdigit, text), () -> filter(!isdigit, SubString(text, 1)),
                     () -> any(flags), () -> all(flags), () -> any(Any[false, place]), () -> all((true, place > 2)), () -> any(open_value(flags)), () -> ntuple(number -> number * place, other), () -> ntuple(identity, 3),
                     () -> ntuple(make_mixed, abs(place)), () -> ntuple(number -> number * place, Val(3)), () -> ntuple(make_mixed, open_value(Val(2))), () -> ntuple(identity, Val(0)), () -> ntuple(identity, Val(-1))]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_joins(text::String)
        return join_calls(join_items, text)
    end

    function test_forms(values::Vector{SubString{String}})::Vector{String}
        numbers = Int[]
        for value in values
            ncodeunits(value) == 0 || push!(numbers, read_number(value))
        end
        other = pop!(numbers)
        place = pop!(numbers)
        floats = Float64[]
        mixed = Any[]
        words = String[]
        for number in numbers
            push!(floats, make_float(number))
            push!(mixed, make_mixed(number))
            push!(words, make_word(number, ""))
        end
        texts = String[]
        for call in [() -> filter(!isempty, words), () -> filter(!=(place), numbers), () -> filter(<(place), numbers), () -> filter(<=(place), floats), () -> filter(>(0.5), floats), () -> filter(>=(place), open_value(mixed)), () -> filter(==(1), mixed),
                     () -> filter(isequal(NaN), floats), () -> filter(!(!isempty), words), () -> filter(!(number -> number > place), numbers), () -> ((number -> number + place) ∘ abs)(other), () -> sort(numbers; by = (number -> number % 3) ∘ abs),
                     () -> (!(!isempty)) === isempty, () -> findall(!is_large, numbers), () -> findfirst(!isempty, open_value(words)), () -> (length ∘ write_number)(place), () -> (write_number ∘ abs ∘ abs)(place), () -> (write_number ∘ max)(place, other),
                     () -> (!<)(place, other), () -> open_value(!isempty)(open_value("")), () -> open_value(==(place))(open_value(other)), () -> (==(place)).x, () -> (==(place)).f === (==), () -> (length ∘ write_number).inner === write_number,
                     () -> (!is_large)("a"), () -> divrem(place, other), () -> divrem(other, 3), () -> isnan(floats[1]), () -> isfinite(floats[1]), () -> isfinite(1 / place), () -> isinf(1 / place), () -> isinf(place), () -> isnan(open_value(mixed[1])),
                     () -> isfinite(open_value(mixed[1])), () -> ndigits(place), () -> ndigits(place * 123456789 * other), () -> ndigits(typemin(Int)), () -> isascii(words[1]), () -> isascii("aé"), () -> isascii('é')]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_forms(text::String)
        return join_calls(test_forms, text)
    end

    # Each character from a place on, in rows of 1,000.
    function run_characters(text::String)
        start = parse(Int, text)
        marks = String[]
        for code in start:(start + 999)
            character = Char(code)
            push!(marks, string(isuppercase(character), islowercase(character), isascii(character), isxdigit(character)))
        end
        return join_texts(marks, " ")
    end
    """

# The order of tuples, texts, symbols and lists, the items at a list of places, the places of a tuple, and `min` and `max` of values with an order. The program uses `make_float` of the one above.
const ORDER_PROGRAM = """
    function make_number(number::Int)::Any
        number % 3 == 0 && return number
        number == 5 && return true
        return make_float(number)
    end
    function make_word(number::Int)::String
        return ("", "a", "ab", "b", "é", "aé", "日", "A", "\\xff", "a\\x01")[number + 1]
    end
    function make_floats(numbers::Vector{Int})::Vector{Float64}
        floats = Float64[]
        for number in numbers
            push!(floats, make_float(number))
        end
        return floats
    end
    function make_numbers(numbers::Vector{Int})::Vector{Any}
        items = Any[]
        for number in numbers
            push!(items, make_number(number))
        end
        return items
    end
    function make_words(numbers::Vector{Int})::Vector{String}
        words = String[]
        for number in numbers
            push!(words, make_word(number))
        end
        return words
    end
    function make_pairs(numbers::Vector{Int})::Vector{Tuple{Int,Float64}}
        pairs = Tuple{Int,Float64}[]
        for (index, number) in enumerate(numbers)
            push!(pairs, (number % 3, make_float(index)))
        end
        return pairs
    end
    function make_open_pairs(numbers::Vector{Int})::Vector{Any}
        pairs = Any[]
        for number in numbers
            push!(pairs, (number % 3, number))
        end
        return pairs
    end
    function make_symbols(numbers::Vector{Int})::Vector{Symbol}
        symbols = Symbol[]
        for number in numbers
            push!(symbols, Symbol(string("s", number)))
        end
        return symbols
    end
    function read_numbers(part::SubString{String})::Vector{Int}
        numbers = Int[]
        for word in split(String(part), ' ')
            ncodeunits(word) == 0 || push!(numbers, read_number(word))
        end
        return numbers
    end
    # Each comparison of two values with an order, for exact types and for values of open types. `LanguageMeaningTest` has the values without an order.
    function compare_known(a::A, b::B)::String where {A, B}
        return string(isless(a, b), a < b, a <= b, a > b, a >= b, cmp(a, b))
    end
    function compare_open(a::Any, b::Any)::String
        return string(isless(a, b), a < b, a <= b, a > b, a >= b, cmp(a, b))
    end
    function compare_both(a::A, b::B)::String where {A, B}
        return string(compare_known(a, b), compare_open(a, b))
    end
    function compare_values(values::Vector{SubString{String}})::Vector{String}
        first, second = read_numbers(values[1]), read_numbers(values[2])
        a, b, c, d = read_number(values[3]), read_number(values[4]), read_number(values[5]), read_number(values[6])
        floats, others = make_floats(first), make_floats(second)
        mixed, more = make_numbers(first), make_numbers(second)
        words, texts = make_words(first), make_words(second)
        word, text = make_word(a), make_word(b)
        return [compare_both((a, c), (b, d)), compare_both((make_float(a), c), (make_float(b), d)), compare_both((word, a), (text, b)), compare_both(((a % 2, word), c), ((b % 2, text), d)),
                compare_both((a, make_float(b)), (make_float(c), d)), compare_both((a % 3, word), (b % 3,)), compare_both((), (a,)), compare_both((), ()),
                compare_both((a > 4, Char(97 + b)), (c > 4, Char(97 + d))), compare_both((Symbol(string("s", a)), first), (Symbol(string("s", b)), second)), compare_both((floats...,), (others...,)), compare_both((mixed...,), (more...,)),
                compare_both((word, first...), (text, second...)), compare_both(make_number(a), make_number(b)),
                compare_both(word, text), compare_both(Symbol(string("s", word)), Symbol(string("s", text))), compare_both(SubString(word, 1), text), compare_both(word, SubString(text, 1)),
                compare_both(first, second), compare_both(floats, others), compare_both(mixed, more), compare_both(words, texts), compare_both([first, second], [second, first]), compare_both([(a, word)], [(b, text)]),
                compare_both(first, a:c), compare_both(a:c, b:d), compare_both(first, floats), compare_both(Any[], first)]
    end
    function run_values(text::String)
        return join_calls(compare_values, text)
    end
    function sort_values(values::Vector{SubString{String}})::Vector{String}
        first, second = read_numbers(values[1]), read_numbers(values[2])
        a, b = read_number(values[3]), read_number(values[4])
        words, pairs = make_words(first), make_pairs(first)
        lists = [first, second, [a], Int[], [a, b]]
        texts = String[]
        for call in [() -> sort(words; lt = isless), () -> sort(words; lt = <, rev = true), () -> sort(pairs), () -> sort(pairs; lt = isless, rev = true), () -> sort(lists), () -> sortperm(pairs), () -> sortperm(lists; rev = true),
                     () -> sort(make_symbols(first)), () -> sort(first; by = number -> (number % 2, make_word(number))), () -> issorted(pairs), () -> issorted(words), () -> searchsortedfirst(sort(pairs), (a, make_float(b))),
                     () -> searchsortedlast(sort(words), make_word(a)), () -> sort(open_value(make_open_pairs(first)))]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_sorts(text::String)
        return join_calls(sort_values, text)
    end
    function take_known(items::A, places::P)::String where {A, P}
        return try_call(() -> items[places])
    end
    function take_open(items::Any, places::Any)::String
        return try_call(() -> items[places])
    end
    function take_both(items::A, places::P)::String where {A, P}
        return string(take_known(items, places), take_open(items, places), try_call(() -> typeof(items[places])))
    end
    function count_places(parts::T)::String where {T}
        text = ""
        for place in eachindex(parts)
            text = string(text, place, parts[place], ";")
        end
        return string(text, eachindex(parts), length(eachindex(parts)), eachindex(open_value(parts)))
    end
    function take_places(values::Vector{SubString{String}})::Vector{String}
        first, places = read_numbers(values[1]), read_numbers(values[2])
        a, b = read_number(values[3]), read_number(values[4])
        floats, mixed, words = make_floats(first), make_numbers(first), make_words(first)
        return [take_both(first, places), take_both(floats, places), take_both(mixed, places), take_both(words, places), take_both(a:12, places), take_both('a':'j', places), take_both(1:2:11, places), take_both(eachindex(first), places),
                take_both(first, Int[]), take_both(first, a:b), take_both(first, [a]), take_both(Int[], [a]), take_both([first, places], [1, 2, 1]), take_both(first, first), take_both((first..., a), a),
                count_places((a, make_word(b))), count_places((first...,)), count_places(()), count_places((a, (b, a), first))]
    end
    function run_places(text::String)
        return join_calls(take_places, text)
    end

    struct Rated
        rank::Int
        name::String
    end
    function Base.isless(a::Rated, b::Rated)::Bool
        return a.rank < b.rank
    end
    function describe_choice(value::Any)::String
        return string(value)
    end
    function describe_choice(value::Rated)::String
        return value.name
    end
    # The smaller and the larger one of two values of one type. Two values can be equal in the order and different in their texts.
    function choose_known(a::T, b::T)::String where {T}
        return string(describe_choice(min(a, b)), " ", describe_choice(max(a, b)))
    end
    function choose_open(a::Any, b::Any)::String
        return string(describe_choice(min(a, b)), " ", describe_choice(max(a, b)))
    end
    function choose_both(a::T, b::T)::String where {T}
        return string(choose_known(a, b), " ", choose_open(a, b))
    end
    function choose_from_known(items::A)::String where {A}
        return string(try_call(() -> describe_choice(minimum(items))), " ", try_call(() -> describe_choice(maximum(items))))
    end
    function choose_from(items::A)::String where {A}
        return string(choose_from_known(items), " ", try_call(() -> describe_choice(minimum(open_value(items)))))
    end
    # Two tuples need known types, because a call with open types can not select a method with a type parameter for a tuple.
    function choose_values(values::Vector{SubString{String}})::Vector{String}
        first, second = read_numbers(values[1]), read_numbers(values[2])
        a, b, c, d = read_number(values[3]), read_number(values[4]), read_number(values[5]), read_number(values[6])
        word, text = make_word(a), make_word(b)
        words, floats = make_words(first), make_floats(first)
        rated, bytes, singles = Rated[], UInt8[], Float32[]
        for (place, number) in enumerate(first)
            push!(rated, Rated(number % 4, string("r", place)))
            push!(bytes, UInt8(20 * number))
            push!(singles, Float32(make_float(number)))
        end
        return [choose_both(word, text), choose_both(SubString(word, 1), SubString(text, 1)), choose_both(Symbol(string("s", word)), Symbol(string("s", text))), choose_both(Char(97 + a), Char(97 + b)), choose_both(a > 4, b > 4),
                choose_both(UInt8(a), UInt8(b)), choose_both(Int8(a - 5), Int8(b - 5)), choose_both(Float32(make_float(a)), Float32(make_float(b))), choose_both(make_float(a), make_float(b)), choose_both(a, b),
                choose_known((a % 3, word), (b % 3, text)), choose_known(((a % 2, c), 'x'), ((b % 2, d), 'y')), choose_both(first, second), choose_both(words, make_words(second)), choose_both(Rated(a % 3, "a"), Rated(b % 3, "b")),
                choose_from(words), choose_from(floats), choose_from(rated), choose_from(bytes), choose_from(singles), choose_from_known(make_pairs(first)), choose_from((word, text)),
                try_call(() -> minimum(number -> make_word(number), first)), try_call(() -> describe_choice(maximum(number -> Rated(number % 4, string(number)), first)))]
    end
    function run_choices(text::String)
        return join_calls(choose_values, text)
    end
    """

"Up to 14 numbers from 0 to 9 for a list, and then two places, which can be outside of the list."
draw_edit_call(random) = (rand(random, 0:9, rand(random, 0:14))..., rand(random, -1:16), rand(random, -1:16))

"Two lists of numbers, of which the second one often starts as the first one, and four numbers."
function draw_order_call(random)
    first = rand(random, 0:9, rand(random, 0:5))
    second = rand(random) < 0.5 ? rand(random, 0:9, rand(random, 0:5)) : [first[1:rand(random, 0:length(first))]; rand(random, 0:9, rand(random, 0:2))]
    return (join(first, " "), join(second, " "), rand(random, 0:9, 4)...)
end

"A list of numbers, places that are mostly in the list, and two numbers."
function draw_place_call(random)
    first = rand(random, 0:9, rand(random, 0:7))
    places = rand(random, rand(random) < 0.7 && !isempty(first) ? (1:length(first)) : (-1:9), rand(random, 0:5))
    return (join(first, " "), join(places, " "), rand(random, 0:9, 2)...)
end

@testset "the functions that order, join and change lists, the order of tuples, texts, symbols and lists, and the smaller and the larger one of two values, give the results of stock Julia" begin
    random = MersenneTwister(1)
    draws = ["run_orders" => draw_edit_call, "run_edits" => draw_edit_call, "run_joins" => draw_edit_call, "run_forms" => draw_edit_call, "run_values" => draw_order_call, "run_sorts" => draw_order_call, "run_places" => draw_place_call, "run_choices" => draw_order_call]
    calls = [name => text for (name, draw) in draws for text in make_call_texts(draw, random)]
    # The code points of UTF-16 for half of a character are no characters.
    characters = ["run_characters" => string(start) for start in 0:1000:1113000 if !(54000 <= start <= 57000)]
    @test compare_small_program(EDIT_PROGRAM * ORDER_PROGRAM, [calls; characters]; is_direct = false) == Dict()
    @test compare_small_program(EDIT_PROGRAM * ORDER_PROGRAM, calls; is_direct = true) == Dict()
end
