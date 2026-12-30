# The functions of the library that write bytes and texts in another form, and that find the words of a command: `bytes2hex`, `base64encode`, `escape_raw_string`, `escape_string` with its characters and keywords, `shell_split` and `rsplit`.
# Stock Julia runs the same calls with its own functions.

using Random

load_helpers("LibraryCalls")

const ENCODING_HEAD = "using Base64\nusing Base: escape_nul, escape_raw_string, need_full_hex, shell_split\n"

"Lists of 0 to 12 bytes, and all bytes in one list."
const BYTE_LISTS = [["UInt8[$(join(rand(Xoshiro(length), UInt8, length), ", "))]" for length in 0:12]; "UInt8[$(join(0:255, ", "))]"]

const RAW_TEXTS = [raw"abc", raw"a\b", raw"a\"b", raw"a\\\"b", raw"a\\", "\\", "\"", "", "é\\\"€"]

"Texts with the characters that a text of a program writes with a `\\`, and with the character 0 before digits and letters."
const ESCAPED_TEXTS = [map(repr, [RAW_TEXTS; "a\$b\$\$"; "\\\$"; "\u200b1\u200bz\U10ffff"; "\xff\xc3a\xe2\x82"]); "\"\\xed\\xa0\\x80\""; "string(Char(0), 1, Char(0), \"a\", Char(0))"; "string(Char(27), Char(7), Char(11), Char(127))"]

"The arguments of `escape_string` after the text."
const ESCAPE_FORMS = ["", ", ()", ", 'a'", ", \"\\\"\\\$\"", ", ('a', '\\n')", ", ['a', '\\\\']", "; keep = '\\n'", "; keep = Any[1, \"a\", 'a', '\\\\']", "; keep = Set(['b', '\"'])", "; keep = 'a':'c'", "; keep = (Char(0), '\"', Char(27))", ", \"a\"; keep = \"ab\"", "; ascii = true", "; fullhex = true", ", (); ascii = true, fullhex = true, keep = \"é\""]
const BROKEN_TEXTS = ["String(UInt8[$bytes])" for bytes in ("0xc0, 0x80", "0xe0, 0x80, 0x80, 0x66", "0xf0, 0x9f, 0x98", "0x80, 0x61", "0xf4, 0x90, 0x80, 0x80", "0x07, 0x08, 0x0b, 0x0c, 0x1b, 0x7f, 0x01", "0xc2, 0xad, 0x31, 0xc2, 0xad, 0x7a")]

"Commands with marks, with `\\`, with a line end after it, and with each error."
const COMMANDS = ["ls -l", "  a  b\t c\n", "a 'b c' d", "a \"b c\" d", "a \"b \\\" c\" 'd \\ e'", "a\\ b c\\  ", "'' \"\"", "a''b\"c\"", "", "   ", "a 'b", "a \"b", "a \\", "\"a \\", "a \\\n  b", "a \\\r\n\tb", "a\\\nb", "\"a\\\n  b\"",
                  "\"\\a \\\$x \\\\\"", "é '€ 😀'", "a|b >c", "a \\\t", "a\\\n"]
const SPLIT_TEXTS = ["", ":", "a", "a:b", "a:b:c", "::a::b::", "é:€:😀", ":a", "a:"]

const ENCODING_CALLS = [["$name($bytes)" for name in ("bytes2hex", "base64encode") for bytes in BYTE_LISTS]; ["base64encode($(repr(text)))" for text in RAW_TEXTS]; "base64encode(codeunits(\"abcd\"))";
                        ["escape_raw_string($(repr(text))$mark)" for text in RAW_TEXTS for mark in ("", ", 'b'")]; ["escape_string(SubString(\"a\\\"b\", 2)$form)" for form in ESCAPE_FORMS[1:3]];
                        ["$name($next)" for name in ("need_full_hex", "escape_nul") for next in ("nothing", "'0'", "'7'", "'8'", "'a'", "'F'", "'g'")]; ["shell_split($(repr(command)))" for command in COMMANDS];
                        ["rsplit($(repr(text)), ':'$options)" for text in SPLIT_TEXTS for options in ("", "; limit = 1", "; limit = 2", "; limit = 3", "; keepempty = false", "; limit = 2, keepempty = false")]]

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

@testset "bytes and texts in another form" begin
    @test compare_bodies(CALL_LIBRARY * read_groups("codeunits.gl", "encoding.gl"), "", [write_body.(ENCODING_CALLS); ESCAPE_BODIES; ESCAPE_BODY]; julia_head = ENCODING_HEAD) == []
end
