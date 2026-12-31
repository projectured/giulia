# The functions of the library that write a text with a `\` before its special characters: `escape_raw_string`, and `escape_string` with its characters and keywords. Stock Julia runs the same calls with its own functions.

load_helpers("EncodingTexts")

"Texts with the characters that a text of a program writes with a `\\`, and with the character 0 before digits and letters."
const ESCAPED_TEXTS = [map(repr, [RAW_TEXTS; "a\$b\$\$"; "\\\$"; "\u200b1\u200bz\U10ffff"; "\xff\xc3a\xe2\x82"]); "\"\\xed\\xa0\\x80\""; "string(Char(0), 1, Char(0), \"a\", Char(0))"; "string(Char(27), Char(7), Char(11), Char(127))"]

"The arguments of `escape_string` after the text."
const ESCAPE_FORMS = ["", ", ()", ", 'a'", ", \"\\\"\\\$\"", ", ('a', '\\n')", ", ['a', '\\\\']", "; keep = '\\n'", "; keep = Any[1, \"a\", 'a', '\\\\']", "; keep = Set(['b', '\"'])", "; keep = 'a':'c'", "; keep = (Char(0), '\"', Char(27))", ", \"a\"; keep = \"ab\"", "; ascii = true", "; fullhex = true", ", (); ascii = true, fullhex = true, keep = \"é\""]
const BROKEN_TEXTS = ["String(UInt8[$bytes])" for bytes in ("0xc0, 0x80", "0xe0, 0x80, 0x80, 0x66", "0xf0, 0x9f, 0x98", "0x80, 0x61", "0xf4, 0x90, 0x80, 0x80", "0x07, 0x08, 0x0b, 0x0c, 0x1b, 0x7f, 0x01", "0xc2, 0xad, 0x31, 0xc2, 0xad, 0x7a")]

const ESCAPE_CALLS = [["escape_raw_string($(repr(text))$mark)" for text in RAW_TEXTS for mark in ("", ", 'b'")]; ["escape_string(SubString(\"a\\\"b\", 2)$form)" for form in ESCAPE_FORMS[1:3]];
                      ["$name($next)" for name in ("need_full_hex", "escape_nul") for next in ("nothing", "'0'", "'7'", "'8'", "'a'", "'F'", "'g'")]]

const ESCAPE_BODY = """
    result = IOBuffer()
    for code in 0:300
        print(result, escape_string(string(Char(code))), escape_string(string(Char(code), code % 10)))
    end
    return String(take!(result))"""

"A body for each form of a call. It writes each text as a result and into an `io`."
const ESCAPE_BODIES = ["""
    result = IOBuffer()
    for text in [$(join([ESCAPED_TEXTS; BROKEN_TEXTS], ", "))]
        println(result, escape_string(text$form))
        escape_string(result, text$form)
    end
    return String(take!(result))""" for form in ESCAPE_FORMS]

@testset "texts with a mark before each special character" begin
    @test compare_encodings([write_body.(ESCAPE_CALLS); ESCAPE_BODIES; ESCAPE_BODY]) == []
end
