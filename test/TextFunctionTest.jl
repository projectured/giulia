# The functions of the library for a text that give its bytes, its lines and its parts: `codeunits`, `chomp`, `isvalid`, `eachsplit`, `pairs` and `sizeof`. Stock Julia runs the same calls with its own functions. It writes the name of its module before the type `CodeUnits`.

load_helpers("LibraryCalls")

# Among the texts are the ends of a line, the limits of UTF-8 and bytes that are no character. A part of a text has another type, so it has a list of its own.
const TEXT_LISTS = ["""["", "abc", "a,b,,c,", "a é\\n\\xff \\xc3\\r\\n", "\\n", "\\r\\n", "ab\\r", "\\xed\\xa0\\x80", "\\xf4\\x90\\x80\\x80", "\\xe0\\x80\\x80", "\\xf0\\x9f\\x98\\x80", "\\xc0\\x80", " x  y "]""",
                    """[SubString("xaé€😀,y", 2), SubString("a,b\\r\\nc\\r\\n", 3), SubString("abc", 2, 1)]"""]
const SPLIT_CALLS = ["eachsplit(text, $separator$options)" for separator in ("','", "\",\"", "\"\"", "isspace", "\"\\r\\n\"") for options in ("", "; limit = 2", "; keepempty = false", "; limit = 1, keepempty = false")]
const TEXT_CALLS = [["collect($call)" for call in SPLIT_CALLS];
                    ["codeunits(text)", "length(codeunits(text))", "codeunits(text) == UInt8[97, 98, 99]", "UInt8[97, 98, 99] == codeunits(text)", "collect(codeunits(text))", "chomp(text)", "isvalid(text)", "sizeof(text)",
                     "collect(eachsplit(text))", "first(eachsplit(text, '\\n'))", "any(part -> part == \"b\", eachsplit(text, ','))", "all(part -> ncodeunits(part) > 0, eachsplit(text, ','))"]]

"A body that makes a call with each text of a list."
write_text_body(call, texts) = "result = \"\"\nfor text in $texts\n    result = string(result, $call, \"|\")\nend\nreturn result"

const PLACE_BODIES = ["""
    result = ""
    for text in $texts
        for place in -1:12
            result = string(result, isvalid(text, place), " ")
        end
        for (place, character) in pairs(text)
            result = string(result, place, character, ";")
        end
    end
    return result""" for texts in TEXT_LISTS]

const BYTE_CALLS = ["codeunits(\"ab\")[3]", "codeunits(\"ab\")[0]", "codeunits(\"abcd\")[2:3]", "codeunits(\"abc\")[2:4]", "sort!(copy(codeunits(\"cab\")))", "last(codeunits(\"cab\"))", "2 in codeunits(\"cab\")",
                    "eltype(codeunits(\"a\"))", "codeunits(\"a\") === codeunits(\"a\")", "typeof(codeunits(\"a\"))"]
const CHARACTER_CALLS = ["isvalid(Char, $number)" for number in (-1, 0, 65, 55295, 55296, 57343, 57344, 1114111, 1114112)]

@testset "the bytes, the lines and the parts of a text" begin
    bodies = [[write_text_body(call, texts) for call in TEXT_CALLS for texts in TEXT_LISTS]; write_body.([BYTE_CALLS; CHARACTER_CALLS]); PLACE_BODIES]
    @test compare_bodies(CALL_LIBRARY * read_groups("codeunits.gl", "eachsplit.gl"), "", bodies; forget = text -> replace(text, "Base.CodeUnits" => "CodeUnits")) == []
end
