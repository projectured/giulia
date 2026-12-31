# `category_code`, `is_id_start_char` and `is_id_char` of each character, and `unsafe_wrap` of a text. Stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const CATEGORIES_OF_CHARACTERS = """
    function open_value(value)::Any
        return value
    end
    function try_call(action::F)::String where {F}
        try
            value = action()
            return string(typeof(value), value)
        catch exception
            return string(typeof(exception))
        end
    end
    # Two letters for each code point: the category, and whether a name can start with the character or have it behind its start.
    function describe_characters(first::Int, last::Int)::String
        kinds = UInt8[]
        for code in first:last
            character = Char(code)
            category = category_code(character)
            if category != category_code(code) || category != category_code(UInt32(code))
                return string("two categories for ", code)
            end
            push!(kinds, UInt8(category + 48))
            push!(kinds, UInt8(48 + is_id_start_char(character) + 2 * is_id_char(character)))
        end
        return String(kinds)
    end
    function describe_character(character::Char)::String
        return string(try_call(() -> category_code(character)), try_call(() -> is_id_start_char(character)), try_call(() -> is_id_char(character)), try_call(() -> category_code(open_value(character))))
    end
    function sum_bytes(bytes::Vector{UInt8})::Int
        return sum(bytes; init = 0) + length(bytes)
    end
    """
const NAMES_OF_JULIA = "const category_code, is_id_start_char, is_id_char = Base.Unicode.category_code, Base.is_id_start_char, Base.is_id_char\n"

@testset "the category of each character and the bytes of a text are those of stock Julia" begin
    ranges = ["return describe_characters($first, $(min(first + 0x7fff, 0x10ffff)))" for first in 0:0x8000:0x10ffff]
    # The bytes of these characters give no code point, or are too many for it.
    broken = ["return describe_character(\"$text\"[1])" for text in ("\\xff", "\\xc3", "\\x80", "\\xed\\xa0\\x80", "\\xc0\\x80", "\\xf4\\x90\\x80\\x80", "\\xe2\\x82")]
    codes = ["return try_call(() -> category_code($code))" for code in ("0x110000", "typemax(Int)", "-1", "UInt8(65)", "open_value(65)", "open_value(1.5)", "true")]
    bytes = ["return string(sum_bytes(unsafe_wrap(Vector{UInt8}, $text)), unsafe_wrap(Vector{UInt8}, $text), typeof(unsafe_wrap(Vector{UInt8}, open_value($text))))" for text in ("\"\"", "\"abc\"", "\"é€\\0\"", "\"\\xff\"")]
    push!(bytes, "return try_call(() -> unsafe_wrap(Vector{UInt8}, open_value(SubString(\"abc\", 2))))")
    @test compare_bodies(CALL_LIBRARY * "\n" * read_groups("codeunits.gl"), CATEGORIES_OF_CHARACTERS, [ranges; broken; codes; bytes]; julia_head = NAMES_OF_JULIA) == []
end
