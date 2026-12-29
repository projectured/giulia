# The functions of the library that write bytes and texts in another form, and that find the words of a command: `bytes2hex`, `base64encode`, `escape_raw_string`, `escape_string`, `shell_split` and `rsplit`.
# Stock Julia runs the same calls with its own functions.

using Random

load_helpers("LibraryCalls")

const ENCODING_HEAD = "using Base64\nusing Base: escape_raw_string, shell_split\n"

"Lists of 0 to 12 bytes, and all bytes in one list."
const BYTE_LISTS = [["UInt8[$(join(rand(Xoshiro(length), UInt8, length), ", "))]" for length in 0:12]; "UInt8[$(join(0:255, ", "))]"]

const RAW_TEXTS = [raw"abc", raw"a\b", raw"a\"b", raw"a\\\"b", raw"a\\", "\\", "\"", "", "é\\\"€"]

"Texts with the characters that a text of a program writes with a `\\`, and with the character 0 before digits and letters."
const ESCAPED_TEXTS = [map(repr, [RAW_TEXTS; "a\$b\$\$"; "\\\$"; "\u200b1\u200bz\U10ffff"; "\xff\xc3a\xe2\x82"]); "\"\\xed\\xa0\\x80\""; "string(Char(0), 1, Char(0), \"a\", Char(0))"; "string(Char(27), Char(7), Char(11), Char(127))"; "SubString(\"a\\\"b\", 2)"]

"Commands with marks, with `\\`, with a line end after it, and with each error."
const COMMANDS = ["ls -l", "  a  b\t c\n", "a 'b c' d", "a \"b c\" d", "a \"b \\\" c\" 'd \\ e'", "a\\ b c\\  ", "'' \"\"", "a''b\"c\"", "", "   ", "a 'b", "a \"b", "a \\", "\"a \\", "a \\\n  b", "a \\\r\n\tb", "a\\\nb", "\"a\\\n  b\"",
                  "\"\\a \\\$x \\\\\"", "é '€ 😀'", "a|b >c", "a \\\t", "a\\\n"]
const SPLIT_TEXTS = ["", ":", "a", "a:b", "a:b:c", "::a::b::", "é:€:😀", ":a", "a:"]

const ENCODING_CALLS = [["$name($bytes)" for name in ("bytes2hex", "base64encode") for bytes in BYTE_LISTS]; ["base64encode($(repr(text)))" for text in RAW_TEXTS]; "base64encode(codeunits(\"abcd\"))";
                        ["escape_raw_string($(repr(text))$mark)" for text in RAW_TEXTS for mark in ("", ", 'b'")]; ["escape_string($text)" for text in ESCAPED_TEXTS]; ["shell_split($(repr(command)))" for command in COMMANDS];
                        ["rsplit($(repr(text)), ':'$options)" for text in SPLIT_TEXTS for options in ("", "; limit = 1", "; limit = 2", "; limit = 3", "; keepempty = false", "; limit = 2, keepempty = false")]]

const ESCAPE_BODY = """
    result = IOBuffer()
    for code in 0:300
        print(result, escape_string(string(Char(code))), escape_string(string(Char(code), code % 10)))
    end
    return String(take!(result))"""

@testset "bytes and texts in another form" begin
    @test compare_bodies(CALL_LIBRARY * read_groups("codeunits.gl", "encoding.gl"), "", [write_body.(ENCODING_CALLS); ESCAPE_BODY]; julia_head = ENCODING_HEAD) == []
end
