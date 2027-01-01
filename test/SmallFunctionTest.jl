# The small functions of the library for texts, lists and numbers: `strip`, `chop`, `replace`, `findnext`, `findprev`, `findall`, `argmin`, `sum`, `zeros` and the others of their groups. Each function gets random
# calls with known and with open types, with texts and with parts of texts, and stock Julia runs the same program with its own functions.

load_helpers("LanguageRun", "SmallFunctionUse")

const TEXT_PROGRAM = """
    function is_mark(character::Char)::Bool
        return character == ',' || character == ' ' || character == 'é'
    end

    function trim(values::Vector{SubString{String}})::Vector{String}
        part = values[1]
        text = String(part)
        wanted = String(values[2])
        character = find_first_character(wanted)
        letters = collect(wanted)
        results = SubString{String}[strip(text), strip(part), lstrip(text), lstrip(part), rstrip(text), rstrip(part), strip(text, character), strip(part, character), lstrip(text, character), lstrip(part, character),
                   rstrip(text, character), rstrip(part, character), strip(text, letters), lstrip(part, letters), rstrip(text, letters), strip(part, (character, ' ')), lstrip(text, (character, 'a')),
                   rstrip(text, ('\\n', character)), strip(text, Set(letters)), lstrip(text, Set(letters)), rstrip(part, Set(letters)), strip(is_mark, text), strip(is_mark, part), lstrip(is_mark, text),
                   rstrip(is_mark, part), strip(open_value(text)), lstrip(open_value(part)), rstrip(open_value(text), open_value(character)), strip(open_value(part), open_value(letters)),
                   lstrip(open_value(is_mark), open_value(text))]
        texts = String[]
        for result in results
            push!(texts, describe_part(result))
        end
        return texts
    end
    function run_trims(text::String)
        return join_calls(trim, text)
    end

    function cut(values::Vector{SubString{String}})::Vector{String}
        part = values[1]
        text = String(part)
        wanted = values[2]
        other = String(wanted)
        head = read_number(values[3])
        tail = read_number(values[4])
        return [describe_part(chop(text)), describe_part(chop(part)), try_call(() -> describe_part(chop(text; head = head, tail = tail))), try_call(() -> describe_part(chop(part; head = head, tail = tail))),
                try_call(() -> describe_part(chop(part; head = head))), try_call(() -> describe_part(chop(open_value(text); tail = tail))), describe_part(chopprefix(text, other)), describe_part(chopprefix(part, wanted)),
                describe_part(chopprefix(text, wanted)), describe_part(chopprefix(part, other)), describe_part(chopsuffix(text, other)), describe_part(chopsuffix(part, wanted)), describe_part(chopsuffix(text, wanted)),
                describe_part(chopsuffix(part, other)), describe_part(chopprefix(open_value(text), open_value(wanted))), describe_part(chopsuffix(open_value(part), open_value(other))), describe_part(SubString(text)),
                describe_part(SubString(part)), try_call(() -> describe_part(SubString(text, head))), try_call(() -> uppercasefirst(text)), try_call(() -> uppercasefirst(part)), try_call(() -> uppercasefirst(open_value(part)))]
    end
    function run_cuts(text::String)
        return join_calls(cut, text)
    end

    function search(values::Vector{SubString{String}})::Vector{String}
        part = values[1]
        text = String(part)
        wanted = values[2]
        other = String(wanted)
        character = find_first_character(other)
        place = read_number(values[3])
        results = Any[findfirst(other, text), findfirst(wanted, part), findfirst(character, text), findfirst(character, part), findfirst(is_mark, text), findfirst(is_mark, part), findlast(other, text),
                      findlast(wanted, part), findlast(character, text), findlast(character, part), findlast(is_mark, text), findlast(is_mark, part), findall(is_mark, text), findall(==(character), part),
                      findall(other, text), findall(wanted, part), findall(other, text; overlap = true), findfirst(open_value(other), open_value(text)), findlast(open_value(character), open_value(part)),
                      findall(open_value(is_mark), open_value(text)), findall(open_value(other), open_value(part); overlap = true),
                      (count(other, text), count(wanted, part), count(other, part; overlap = true), count(character, text), count(character, part; overlap = true)),
                      (count("", text), count(other, ""), count("", ""; overlap = true), count(open_value(other), open_value(part)), count(open_value(character), open_value(text); overlap = true))]
        texts = String[]
        for result in results
            push!(texts, string(result))
        end
        # The bytes decide the order, also in a text that is not UTF-8.
        push!(texts, string(cmp(part, wanted), cmp(part, other), cmp(other, part), cmp(text, other), cmp(open_value(part), open_value(wanted)), sort([part, wanted, part]) == sort([wanted, part, part])))
        push!(texts, try_call(() -> findnext(other, text, place)))
        push!(texts, try_call(() -> findnext(wanted, part, place)))
        push!(texts, try_call(() -> findnext(character, text, place)))
        push!(texts, try_call(() -> findnext(==(character), part, place)))
        push!(texts, try_call(() -> findnext(is_mark, text, place)))
        push!(texts, try_call(() -> findnext(open_value(is_mark), open_value(part), open_value(place))))
        push!(texts, try_call(() -> findnext(open_value(other), open_value(text), open_value(place))))
        # From a place near the start and from one near the end of the text. In Julia, only a search with a function throws at a place inside of a character.
        for start in (place, ncodeunits(text) - place)
            push!(texts, try_call(() -> findprev(other, text, start)))
            push!(texts, try_call(() -> findprev(wanted, part, start)))
            push!(texts, try_call(() -> findprev(character, text, start)))
            push!(texts, try_call(() -> findprev(character, part, start)))
            push!(texts, try_call(() -> findprev(==(character), part, start)))
            push!(texts, try_call(() -> findprev(isequal(character), text, start)))
            push!(texts, try_call(() -> findprev(!=(character), text, start)))
            push!(texts, try_call(() -> findprev(is_mark, text, start)))
            push!(texts, try_call(() -> findprev(open_value(is_mark), open_value(part), open_value(start))))
            push!(texts, try_call(() -> findprev(open_value(==(character)), open_value(text), open_value(start))))
            push!(texts, try_call(() -> findprev(open_value(other), open_value(part), open_value(start))))
        end
        return texts
    end
    function run_searches(text::String)
        return join_calls(search, text)
    end

    function put_in_brackets(value)::String
        return string("<", value, ">")
    end
    function change(values::Vector{SubString{String}})::Vector{String}
        part = values[1]
        text = String(part)
        first = String(values[2])
        second = String(values[3])
        third = String(values[4])
        count = read_number(values[5])
        character = find_first_character(first)
        letters = collect(second)
        return [replace(text, first => second), replace(part, first => second), replace(text, first => second, second => third), replace(part, first => third, second => first, third => second), replace(text, character => second),
                replace(text, character => 'x'), replace(text, first => 'é'), replace(text, first => put_in_brackets), replace(text, character => put_in_brackets), replace(text, is_mark => ""),
                replace(part, is_mark => put_in_brackets), replace(text, letters => "_"), replace(text, Set(letters) => put_in_brackets), replace(text, (character, 'a') => second), replace(text, values[2] => values[3]),
                replace(text, first => 12), replace(text, character => "", is_mark => "-", first => put_in_brackets, second => third),
                try_call(() -> replace(text, first => second; count = count)), try_call(() -> replace(part, is_mark => "=="; count = count)), try_call(() -> replace(text, first => second, is_mark => third; count = count)),
                replace(open_value(text), open_value(first) => open_value(second)), try_call(() -> replace(open_value(part), open_value(first) => open_value(second), open_value(character) => open_value(third); count = open_value(count)))]
    end
    function run_changes(text::String)
        return join_calls(change, text)
    end

    # Each character from a place on, in rows of 1,000.
    function run_characters(text::String)
        start = parse(Int, text)
        marks = String[]
        for code in start:(start + 999)
            character = Char(code)
            push!(marks, string(isspace(character), Int(titlecase(character)) - code))
        end
        return join_texts(marks, " ")
    end
    """

const LIST_PROGRAM = """
    mutable struct Item
        size::Float64
    end
    function make_float(number::Int)::Float64
        number == 9 && return NaN
        number == 8 && return -0.0
        number == 7 && return Inf
        return number / 4
    end
    function make_mixed(number::Int)::Any
        number % 2 == 0 && return number
        return make_float(number)
    end
    function is_large(number)::Bool
        return number > 1
    end
    function find_places(values::Vector{SubString{String}})::Vector{String}
        numbers = Int[]
        for value in values
            ncodeunits(value) == 0 || push!(numbers, read_number(value))
        end
        place = pop!(numbers)
        floats = Float64[]
        mixed = Any[]
        flags = Bool[]
        bytes = UInt8[]
        items = Item[]
        for number in numbers
            push!(floats, make_float(number))
            push!(mixed, make_mixed(number))
            push!(flags, number > 2)
            push!(bytes, UInt8(number + 240 * (number % 2)))
            push!(items, Item(make_float(number)))
        end
        texts = String[]
        for call in [() -> findnext(is_large, numbers, place), () -> findnext(==(3), numbers, place), () -> findnext(is_large, open_value(mixed), open_value(place)), () -> findlast(is_large, numbers),
                     () -> findprev(is_large, numbers, place), () -> findprev(==(3), numbers, place), () -> findprev(is_large, open_value(mixed), open_value(place)), () -> findprev(is_large, 0:place, place), () -> findprev(flag -> flag, flags, place),
                     () -> findlast(==(3), numbers), () -> findlast(is_large, open_value(mixed)), () -> findlast(is_large, 0:place), () -> findall(is_large, numbers), () -> findall(flags), () -> findall(is_large, open_value(mixed)),
                     () -> findall(is_large, -1:place), () -> argmin(number -> abs(number - 3), numbers), () -> argmin(make_float, numbers), () -> argmin(item -> item.size, items).size, () -> argmin(make_mixed, open_value(numbers)),
                     () -> argmin(number -> (number - 2) * (number - 2), 0:place), () -> argmin(make_float, (numbers...,)), () -> argmin(numbers), () -> argmin(floats), () -> argmin(open_value(mixed)), () -> argmin((floats...,)),
                     () -> sum(numbers), () -> sum(flags), () -> sum(bytes), () -> sum(floats), () -> sum(open_value(numbers)), () -> sum(make_float, numbers), () -> sum(item -> item.size, items), () -> sum(is_large, numbers),
                     () -> sum(numbers; init = 0), () -> sum(numbers; init = 0.5), () -> sum(make_float, numbers; init = 0.0), () -> sum(floats; init = 1), () -> sum(1:place), () -> sum((numbers..., 1)), () -> sum((floats..., 1)),
                     () -> sum(open_value(mixed); init = 0), () -> zeros(place), () -> zeros(Int, place), () -> zeros(Float64, open_value(place)), () -> zeros(open_value(Int32), 2), () -> typeof(zeros(UInt8, length(numbers))),
                     () -> fill('a', place), () -> fill(open_value(items), 1) == [items], () -> typeof(fill(open_value(1.5), 2))]
            push!(texts, try_call(call))
        end
        return texts
    end
    function run_lists(text::String)
        return join_calls(find_places, text)
    end
    """

function draw_text_call(random)
    text = draw_small_text(random, 8)
    return (text, draw_wanted(random, text), rand(random, -1:6), rand(random, -1:4))
end

function draw_change_call(random)
    text = draw_small_text(random, 8)
    return (text, draw_wanted(random, text), draw_wanted(random, text), draw_wanted(random, text), rand(random, -1:4))
end

"Up to 14 numbers, because the order of the additions of 16 floats depends on the processor in stock Julia, and then a place."
draw_list_call(random) = (rand(random, 0:9, rand(random, 0:14))..., rand(random, -1:16))

"""
The sum or the product with the order that Giulia has on each processor: four rows of 8 floats, then one row of 4, then one float after the other. A list with more than 1,024 floats has two halves.
Stock Julia has this order on a processor with AVX-512, but not in each process, so a comparison with it can not have a list of 16 floats or more. `neutral` is the float that changes no other one.
"""
function join_in_rows(join, neutral, items)
    length(items) < 16 && return foldl(join, items; init = neutral)
    middle = (length(items) + 1) ÷ 2
    length(items) > 1024 && return join(join_in_rows(join, neutral, items[1:middle]), join_in_rows(join, neutral, items[middle+1:end]))
    total, rest = join(items[1], items[2]), items[3:end]
    for (width, rows) in ((8, 4), (4, 1))
        count = length(rest) ÷ (width * rows) * width * rows
        count == 0 && continue
        lanes = fill(neutral, width, rows)
        lanes[1] = total
        for block in Iterators.partition(rest[1:count], width * rows)
            lanes .= join.(lanes, reshape(block, width, rows))
        end
        row = foldl((joined, lane) -> join.(lane, joined), eachcol(lanes))
        while length(row) > 1
            row = join.(row[1:end÷2], row[end÷2+1:end])
        end
        total, rest = only(row), rest[count+1:end]
    end
    return foldl(join, rest; init = total)
end

const FLOAT_PROGRAM = """
    function read_floats(text::String)
        items = Float64[]
        for part in split(text, ' ')
            push!(items, reinterpret(Float64, parse(Int, String(part))))
        end
        return items
    end
    function run_sum(text::String)
        return string(reinterpret(Int, sum(read_floats(text))::Float64))
    end
    function run_product(text::String)
        return string(reinterpret(Int, prod(read_floats(text))::Float64))
    end
    """

@testset "the small functions for texts give the results of stock Julia" begin
    random = MersenneTwister(1)
    texts = make_call_texts(draw_text_call, random)
    calls = [name => text for name in ("run_trims", "run_cuts", "run_searches") for text in texts]
    append!(calls, ["run_changes" => text for text in make_call_texts(draw_change_call, random)])
    # The code points of UTF-16 for half of a character are no characters.
    characters = ["run_characters" => string(start) for start in 0:1000:1113000 if !(54000 <= start <= 57000)]
    @test compare_small_program(TEXT_PROGRAM, [calls; characters]; is_direct = false) == Dict()
    @test compare_small_program(TEXT_PROGRAM, calls; is_direct = true) == Dict()
end

@testset "the small functions for lists give the results of stock Julia" begin
    calls = ["run_lists" => text for text in make_call_texts(draw_list_call, MersenneTwister(2))]
    @test compare_small_program(LIST_PROGRAM, calls; is_direct = false) == Dict()
    @test compare_small_program(LIST_PROGRAM, calls; is_direct = true) == Dict()
end

@testset "the sum and the product of a long list of floats have one order on each processor" begin
    random = MersenneTwister(3)
    counts = [1:70; 1022:1030; 2047:2052; rand(random, 70:1022, 40); 5000]
    lists = [randn(random, count) .* 10.0 .^ rand(random, -8:8, count) for count in counts]
    push!(lists, fill(-0.0, 100), fill(-0.0, 3))
    factors = [1 .+ randn(random, count) ./ 100 for count in counts]
    calls = [["run_sum" => list for list in lists]; ["run_product" => list for list in factors]]
    results = run_calls(compile_program("$SMALL_LIBRARY\n$FLOAT_PROGRAM"), [name => join(reinterpret.(Int, list), " ") for (name, list) in calls])
    expected = [[join_in_rows(+, -0.0, list) for list in lists]; [join_in_rows(*, 1.0, list) for list in factors]]
    @test [(name, length(list)) for ((name, list), value, result) in zip(calls, expected, results) if result.text != string(reinterpret(Int, value))] == []
end
