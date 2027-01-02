# `SubString{String}`, a part of a text, and `split`, which gives such parts. The program calls each function with known and with open types, and stock Julia runs the same program with its
# own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const PART_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "order.gl", "number.gl", "list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "type.gl", "substring.gl"]), "\n")

const PART_PROGRAM = """
    function open_value(value)::Any
        return value
    end
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end
    function describe_part(part::SubString{String})::String
        text = string(length(part), " ", ncodeunits(part), " ", isempty(part), " <", part, "> ", repr(part), " ", String(part), " ", String(part) isa String, ":")
        for character in part
            text = string(text, character, ",")
        end
        return text
    end
    function describe_parts(parts::Vector{SubString{String}})::String
        text = string(length(parts), " ", parts)
        for part in parts
            text = string(text, "; ", describe_part(part))
        end
        return text
    end

    function run_split(text::String)
        lines = split(text, '\\n')
        return string(describe_parts(lines), " | ", length(split(text, 'é')), describe_parts(split(text, ' '; keepempty = false)), typeof(lines), eltype(lines))
    end
    function run_limits(text::String)
        parts = String[]
        for limit in -1:4
            append!(parts, [describe_parts(split(text, ' '; limit = limit)), describe_parts(split(text, '\\n'; limit = limit, keepempty = false))])
        end
        return join_texts(parts, " | ")
    end
    function run_open_split(content::String)
        text = open_value(content)
        result = ""
        for part in split(text, open_value(' '))
            result = string(result, String(part), "/", open_value(part), "/", length(open_value(part)), ",")
        end
        return result
    end
    # A text from each part, as the editor makes the lines of a text block.
    function make_line(text::AbstractString)::String
        return String(text)
    end
    function run_lines(content::String)
        lines = String[]
        for part in split(content, '\\n')
            push!(lines, make_line(part))
        end
        push!(lines, make_line(content))
        return join_texts(lines, "|")
    end
    function run_comparisons(text::String)
        parts = split(text, ' ')
        result = ""
        for part in parts
            word = String(part)
            result = string(result, part == word, word == part, part == text, part != word, part == parts[1], isequal(part, parts[1]), isequal(part, word), isequal(word, part), hash(part) == hash(word), open_value(part) == open_value(word), open_value(word) == open_value(part), part isa AbstractString,
                part isa String, " ")
        end
        return result
    end
    function run_products(text::String)
        values = Any["a", 'é', SubString("bcd", 2), ""]
        results = String[]
        for part in split(text, ' ')
            push!(values, part)
            append!(results, String[part * part, part * "x", "x" * part, part * 'y', 'z' * part, "(" * part * ")"])
        end
        for first in values
            for second in values
                push!(results, first * second)
            end
        end
        return join_texts(results, "|")
    end
    # The number in each part, whose type is known or not.
    function read_number(text::AbstractString)::String
        return repr(tryparse(Float64, text))
    end
    function run_numbers(text::String)
        results = String[]
        for part in split(text, ' ')
            append!(results, [repr(tryparse(Int, part)), repr(tryparse(Bool, part)), read_number(part), read_number(String(part)), try_call(() -> parse(Int, part)),
                              try_call(() -> parse(UInt8, open_value(part)::AbstractString))])
        end
        return join_texts(results, "|")
    end
    function run_parts(text::String)
        parts = String[]
        for first in 0:(ncodeunits(text) + 1)
            for last in 0:(ncodeunits(text) + 1)
                push!(parts, try_call(() -> describe_part(SubString(text, first, last))))
            end
        end
        return join_texts(parts, "; ")
    end
    # A text that is no `String` becomes one before a call of C, and a method of the program can do this. In Julia, C gets the address of a part in the whole text, so each call with a part has its count of bytes.
    const PART_C = "libc.so.6"
    struct MarkedText <: AbstractString
        text::String
    end
    function Base.String(marked::MarkedText)
        return string(marked.text, "!")
    end
    function count_part_bytes(text::AbstractString)
        return Int(ccall((:strlen, PART_C), Csize_t, (Ptr{UInt8},), text))
    end
    function compare_parts(first::SubString{String}, second, count::Int)::Int
        return sign(Int(ccall((:strncmp, PART_C), Cint, (Ptr{Int8}, Ptr{UInt8}, Csize_t), first, second::AbstractString, Csize_t(count))))
    end
    function run_c_texts(text::String)
        counts = [count_part_bytes(text), count_part_bytes(MarkedText(text))]
        for part in split(text, ' ')
            size = ncodeunits(part)
            append!(counts, [compare_parts(part, open_value(part), size), compare_parts(part, open_value(text), size), compare_parts(part, MarkedText("a"), min(size, 1))])
        end
        return string(counts, " ", try_call(() -> count_part_bytes(open_value(5))))
    end
    """

const PART_TEXTS = let random = MersenneTwister(1)
    ["", " ", "\n", "a", "a b", " a  b ", "a\n\nb\n", "é ü\nß 😀", "\n \n", "abc", "\xff a\x80 é\xc3", (join(rand(random, ["a", "b", " ", " ", "\n", "é", "😀", "word"], rand(random, 0:14))) for _ in 1:20)...]
end

@testset "a part of a text gives the results of stock Julia" begin
    calls = [name => text for name in ["run_split", "run_limits", "run_open_split", "run_lines", "run_comparisons", "run_products", "run_c_texts"] for text in PART_TEXTS]
    append!(calls, ["run_parts" => text for text in ("", "ab", "aé😀b", "a\xffb")])
    append!(calls, ["run_numbers" => text for text in ("", "1 22 -3 0x1f", "true 1.5 \t7\n x é", "9223372036854775808 300 1e3")])
    for is_direct in (false, true)
        @test find_differences(compile_program(string(PART_LIBRARY, TEXT_FUNCTIONS, PART_PROGRAM); is_direct), TEXT_FUNCTIONS * PART_PROGRAM, calls) == []
    end
end
