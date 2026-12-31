# The programs of `SmallFunctionTest`, `OrderFunctionTest`, `PartFunctionTest` and `CollectionFunctionTest`: the groups of the library that they use, the helpers that read random calls from a text, and the comparison of the results with stock Julia.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const SMALL_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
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

"The number of texts with 100 calls each. With 100 texts, each function has 10,000 calls."
const TEXT_COUNT = parse(Int, get(ENV, "GIULIA_SMALL_FUNCTION_TEXTS", "3"))

make_call_texts(draw, random) = [join((join(draw(random), "\2") for _ in 1:100), "\1") for _ in 1:TEXT_COUNT]

"The pieces of a random text: characters with one to four bytes, spaces of each kind, and bytes that are no character."
const SMALL_PIECES = ["a", "b", "ab", "A", "aa", ",", ", ", " ", " ", "  ", "\n", "\t", "\r\n", "0", "é", "É", "ß", "ǆ", "Σ", "日", "\u301", "€", "😀", "\u85", "\ua0", "\u2003", "\u3000", "\xc3", "\xa9", "\xe2\x82", "\xff", "\xf0\x9f", "\0"]
draw_small_text(random, limit) = join(rand(random, SMALL_PIECES, rand(random, 0:limit)))

"A part of the text by its bytes, so that a search finds something, or another text. It can start or end in the middle of a character."
function draw_wanted(random, text)
    (ncodeunits(text) == 0 || rand(random) < 0.4) && return draw_small_text(random, 2)
    first = rand(random) < 0.3 ? 1 : rand(random, 1:ncodeunits(text))
    last = rand(random) < 0.3 ? ncodeunits(text) : min(ncodeunits(text), first + rand(random, 0:3))
    return String(codeunits(text)[first:last])
end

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
The first difference of each kind between a program of the language and stock Julia, which runs the same program with its own functions. With `is_direct`, a call with a value of an open type calls the
methods itself, as in an executable. `more_library` has groups of the library beside those of `SMALL_LIBRARY`.
"""
compare_small_program(text, calls; is_direct, more_library = "") =
    find_result_differences(find_differences(compile_program(string(SMALL_LIBRARY, more_library, TEXT_FUNCTIONS, SMALL_HELPERS, text); is_direct, starts = RUN_FUNCTIONS), string(TEXT_FUNCTIONS, SMALL_HELPERS, text), calls))
