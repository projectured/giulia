# `category_code`, `isnumeric`, `is_id_start_char`, `is_id_char` and `isidentifier` of each character, and `unsafe_wrap` of a text. Stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls", "SmallFunctionUse")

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
    # Two letters for each code point: the category, and whether a name can start with the character, can have it behind its start, and whether it is a number.
    function describe_characters(first::Int, last::Int)::String
        kinds = UInt8[]
        for code in first:last
            character = Char(code)
            category = category_code(character)
            if category != category_code(code) || category != category_code(UInt32(code))
                return string("two categories for ", code)
            end
            push!(kinds, UInt8(category + 48))
            push!(kinds, UInt8(48 + is_id_start_char(character) + 2 * is_id_char(character) + 4 * isnumeric(character)))
        end
        return String(kinds)
    end
    function describe_character(character::Char)::String
        return string(try_call(() -> category_code(character)), try_call(() -> is_id_start_char(character)), try_call(() -> is_id_char(character)), try_call(() -> isnumeric(character)), try_call(() -> category_code(open_value(character))), isvalid(character), isidentifier(string("a", character)))
    end
    function sum_bytes(bytes::Vector{UInt8})::Int
        return sum(bytes; init = 0) + length(bytes)
    end
    """
const NAMES_OF_JULIA = "const category_code, is_id_start_char, is_id_char, isidentifier = Base.Unicode.category_code, Base.is_id_start_char, Base.is_id_char, Base.isidentifier\n"

@testset "the category of each character and the bytes of a text are those of stock Julia" begin
    ranges = ["return describe_characters($first, $(min(first + 0x7fff, 0x10ffff)))" for first in 0:0x8000:0x10ffff]
    # The bytes of these characters give no code point, or are too many for it.
    broken = ["return describe_character(\"$text\"[1])" for text in ("\\xff", "\\xc3", "\\x80", "\\xed\\xa0\\x80", "\\xc0\\x80", "\\xf4\\x90\\x80\\x80", "\\xe2\\x82", "\\xc1\\xbf", "\\xe0\\x80\\x80", "a", "\\x7f", "é", "\\xed\\x9f\\xbf", "\\xf4\\x8f\\xbf\\xbf")]
    codes = ["return try_call(() -> category_code($code))" for code in ("0x110000", "typemax(Int)", "-1", "0x10ffff", "Int8(-3)", "UInt8(65)", "open_value(65)", "open_value(1.5)", "true")]
    bytes = ["return string(sum_bytes(unsafe_wrap(Vector{UInt8}, $text)), unsafe_wrap(Vector{UInt8}, $text), typeof(unsafe_wrap(Vector{UInt8}, open_value($text))), Vector{UInt8}($text), typeof(Vector{UInt8}(open_value($text))))" for text in ("\"\"", "\"abc\"", "\"é€\"", "\"\\xff\"")]
    push!(bytes, "return string(Vector{UInt8}(SubString(\"aébc\", 2, 4)), Vector{UInt8}(open_value(SubString(\"abc\", 2))))")
    push!(bytes, "return try_call(() -> unsafe_wrap(Vector{UInt8}, open_value(SubString(\"abc\", 2))))")
    @test compare_bodies(CALL_LIBRARY * "\n" * read_groups("codeunits.gl"), CATEGORIES_OF_CHARACTERS, [ranges; broken; codes; bytes]; julia_head = NAMES_OF_JULIA) == []
end

const NAME_PROGRAM = """
    # For each code point, 0 for a character that a name can not have, 1 for one that it can start with, and 2 for one that it can have only behind its first one.
    function run_characters(text::String)::String
        kinds = UInt8[]
        for code in 0:1114111
            character = string(Char(code))
            kind = 48
            if isidentifier(character)
                kind = 49
            elseif isidentifier(string("a", character))
                kind = 50
            end
            push!(kinds, UInt8(kind))
        end
        return String(copy(kinds))
    end
    function run_names(text::String)::String
        lines = String[]
        for name in split(text, '\\n')
            push!(lines, string(isidentifier(name), isidentifier(String(name)), isidentifier(Symbol(name))))
        end
        return join_texts(lines, "\\n")
    end
    """

@testset "`isidentifier` knows each character of stock Julia" begin
    names = ["", "a", "a1", "1a", "a!", "!a", "true", "false", "trues", "nothing", "end", "αβ", "a b", "x′", "∑", "é", "e\u301", "\u301", "a\xff", "\xc3", "_", "a.b", "日本", "😀"]
    characters, listed = run_calls(compile_program(string(SMALL_LIBRARY, TEXT_FUNCTIONS, NAME_PROGRAM)), ["run_characters" => "", "run_names" => join(names, "\n")]; time_limit = 60.0)
    describe_character(text) = Base.isidentifier(text) ? '1' : Base.isidentifier("a" * text) ? '2' : '0'
    @test characters.text == join(describe_character(string(Char(code))) for code in 0:0x10ffff)
    @test listed.text == join((string(Base.isidentifier(name))^3 for name in names), "\n")
end
