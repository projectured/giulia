# The small functions of the library for texts, lists and numbers: `strip`, `chop`, `replace`, `findnext`, `findall`, `argmin`, `sum`, `zeros` and the others of their groups. Each function gets random
# calls with known and with open types, with texts and with parts of texts, and stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const SMALL_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                                    "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl"]), "\n")

# The helpers of the program. A text holds many calls with a `\1` between them, and a call holds its values with a `\2` between them.
const SMALL_HELPERS = """
    function open_value(value)::Any
        return value
    end
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            name = string(nameof(typeof(exception)))
            # Giulia gives the name of this one with its module and its type (fault 121).
            occursin("InvalidCharError", name) && return "throws InvalidCharError"
            return string("throws ", name)
        end
    end
    function describe_part(part::SubString{String})::String
        return string(part.offset, "+", part.ncodeunits, "<", part, ">")
    end
    function read_calls(text::String)::Vector{Vector{SubString{String}}}
        calls = Vector{SubString{String}}[]
        for call in split(text, '\\x01')
            push!(calls, split(String(call), '\\x02'))
        end
        return calls
    end
    function find_first_character(text::String)::Char
        if ncodeunits(text) == 0
            return ' '
        end
        return text[1]
    end
    function read_number(part::SubString{String})::Int
        return parse(Int, String(part))
    end
    # The text of the results has a `\\3` between two results and a `\\4` between two calls.
    function join_calls(run::F, text::String)::String where {F}
        lines = String[]
        for values in read_calls(text)
            push!(lines, join_texts(run(values), "\\x03"))
        end
        return join_texts(lines, "\\x04")
    end
    """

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
                      findall(open_value(is_mark), open_value(text)), findall(open_value(other), open_value(part); overlap = true)]
        texts = String[]
        for result in results
            push!(texts, string(result))
        end
        push!(texts, try_call(() -> findnext(other, text, place)))
        push!(texts, try_call(() -> findnext(wanted, part, place)))
        push!(texts, try_call(() -> findnext(character, text, place)))
        push!(texts, try_call(() -> findnext(==(character), part, place)))
        push!(texts, try_call(() -> findnext(is_mark, text, place)))
        push!(texts, try_call(() -> findnext(open_value(is_mark), open_value(part), open_value(place))))
        push!(texts, try_call(() -> findnext(open_value(other), open_value(text), open_value(place))))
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

const SMALL_PIECES = ["a", "b", "ab", "A", "aa", ",", ", ", " ", " ", "  ", "\n", "\t", "\r\n", "0", "é", "É", "ß", "ǆ", "Σ", "日", "\u301", "€", "😀", "\u85", "\ua0", "\u2003", "\u3000", "\xc3", "\xa9", "\xe2\x82", "\xff", "\xf0\x9f", "\0"]
draw_small_text(random, limit) = join(rand(random, SMALL_PIECES, rand(random, 0:limit)))

"A part of the text by its bytes, so that a search finds something, or another text. It can start or end in the middle of a character."
function draw_wanted(random, text)
    (ncodeunits(text) == 0 || rand(random) < 0.4) && return draw_small_text(random, 2)
    first = rand(random) < 0.3 ? 1 : rand(random, 1:ncodeunits(text))
    last = rand(random) < 0.3 ? ncodeunits(text) : min(ncodeunits(text), first + rand(random, 0:3))
    return String(codeunits(text)[first:last])
end

"The number of texts with 100 calls each. With 100 texts, each function has 10,000 calls."
const TEXT_COUNT = parse(Int, get(ENV, "GIULIA_SMALL_FUNCTION_TEXTS", "3"))

make_call_texts(draw, random) = [join((join(draw(random), "\2") for _ in 1:100), "\1") for _ in 1:TEXT_COUNT]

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

"The first difference of each kind: the name of the function of the program, the number of the result, the two results and the values of the call."
function find_result_differences(differences)
    found = Dict{Any,Any}()
    for (call, expected, result) in differences
        if (Symbol(result.outcome) != :passed || expected[1] != result.outcome)
            get!(found, call.first, (expected[1], result.outcome, first(result.text, 300)))
            continue
        end
        for (values, lines...) in zip(split(call.second, '\1'), split(expected[2], '\4'), split(result.text, '\4')), (place, pair) in enumerate(zip(split.(lines, '\3')...))
            allequal(pair) || get!(found, (call.first, place), (pair..., split(values, '\2')))
        end
    end
    return found
end

"""
The sum with the order of the additions that Giulia has on each processor: four rows of 8 floats, then one row of 4, then one float after the other. A list with more than 1,024 floats has two halves.
Stock Julia has this order on a processor with AVX-512, but not in each process, so a comparison with it can not have a list of 16 floats or more.
"""
function add_in_rows(items)
    length(items) < 16 && return foldl(+, items; init = -0.0)
    middle = (length(items) + 1) ÷ 2
    length(items) > 1024 && return add_in_rows(items[1:middle]) + add_in_rows(items[middle+1:end])
    total, rest = items[1] + items[2], items[3:end]
    for (width, rows) in ((8, 4), (4, 1))
        count = length(rest) ÷ (width * rows) * width * rows
        count == 0 && continue
        lanes = fill(-0.0, width, rows)
        lanes[1] = total
        for block in Iterators.partition(rest[1:count], width * rows)
            lanes .+= reshape(block, width, rows)
        end
        row = foldl((sum, lane) -> lane .+ sum, eachcol(lanes))
        while length(row) > 1
            row = row[1:end÷2] .+ row[end÷2+1:end]
        end
        total, rest = only(row), rest[count+1:end]
    end
    return foldl(+, rest; init = total)
end

const SUM_PROGRAM = """
    function run_sum(text::String)
        items = Float64[]
        for part in split(text, ' ')
            push!(items, reinterpret(Float64, parse(Int, String(part))))
        end
        return string(reinterpret(Int, sum(items)::Float64))
    end
    """

@testset "the small functions for texts give the results of stock Julia" begin
    random = MersenneTwister(1)
    texts = make_call_texts(draw_text_call, random)
    calls = [name => text for name in ("run_trims", "run_cuts", "run_searches") for text in texts]
    append!(calls, ["run_changes" => text for text in make_call_texts(draw_change_call, random)])
    # The code points of UTF-16 for half of a character are no characters.
    characters = ["run_characters" => string(start) for start in 0:1000:1113000 if !(54000 <= start <= 57000)]
    text = SMALL_HELPERS * TEXT_PROGRAM
    for (is_direct, calls) in (false => [calls; characters], true => calls)
        @test find_result_differences(find_differences(compile_program(string(SMALL_LIBRARY, TEXT_FUNCTIONS, text); is_direct), TEXT_FUNCTIONS * text, calls)) == Dict()
    end
end

@testset "the small functions for lists give the results of stock Julia" begin
    text = SMALL_HELPERS * LIST_PROGRAM
    calls = ["run_lists" => text for text in make_call_texts(draw_list_call, MersenneTwister(2))]
    for is_direct in (false, true)
        @test find_result_differences(find_differences(compile_program(string(SMALL_LIBRARY, TEXT_FUNCTIONS, text); is_direct), TEXT_FUNCTIONS * text, calls)) == Dict()
    end
end

@testset "the sum of a long list of floats has one order on each processor" begin
    random = MersenneTwister(3)
    lists = [randn(random, count) .* 10.0 .^ rand(random, -8:8, count) for count in [1:70; 1022:1030; 2047:2052; rand(random, 70:1022, 40); 5000]]
    push!(lists, fill(-0.0, 100), fill(-0.0, 3))
    results = run_calls(compile_program("$SMALL_LIBRARY\n$SUM_PROGRAM"), ["run_sum" => join(reinterpret.(Int, list), " ") for list in lists])
    @test [length(list) for (list, result) in zip(lists, results) if result.text != string(reinterpret(Int, add_in_rows(list)))] == []
end
