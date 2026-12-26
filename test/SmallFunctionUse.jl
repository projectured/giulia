# The programs of `SmallFunctionTest` and `OrderFunctionTest`: the groups of the library that they use, the helpers that read random calls from a text, and the comparison of the results with stock Julia.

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
methods itself, as in an executable.
"""
compare_small_program(text, calls; is_direct) =
    find_result_differences(find_differences(compile_program(string(SMALL_LIBRARY, TEXT_FUNCTIONS, SMALL_HELPERS, text); is_direct), string(TEXT_FUNCTIONS, SMALL_HELPERS, text), calls))
