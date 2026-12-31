# The functions of the library that write bytes in another form, and that find the words of a command: `bytes2hex`, `base64encode`, `shell_split` and `rsplit`. Stock Julia runs the same calls with its own functions.

using Random

load_helpers("EncodingTexts")

"Lists of 0 to 12 bytes, and all bytes in one list."
const BYTE_LISTS = [["UInt8[$(join(rand(Xoshiro(length), UInt8, length), ", "))]" for length in 0:12]; "UInt8[$(join(0:255, ", "))]"]

"Commands with marks, with `\\`, with a line end after it, and with each error."
const COMMANDS = ["ls -l", "  a  b\t c\n", "a 'b c' d", "a \"b c\" d", "a \"b \\\" c\" 'd \\ e'", "a\\ b c\\  ", "'' \"\"", "a''b\"c\"", "", "   ", "a 'b", "a \"b", "a \\", "\"a \\", "a \\\n  b", "a \\\r\n\tb", "a\\\nb", "\"a\\\n  b\"",
                  "\"\\a \\\$x \\\\\"", "é '€ 😀'", "a|b >c", "a \\\t", "a\\\n"]
const SPLIT_TEXTS = ["", ":", "a", "a:b", "a:b:c", "::a::b::", "é:€:😀", ":a", "a:"]

const ENCODING_CALLS = [["$name($bytes)" for name in ("bytes2hex", "base64encode") for bytes in BYTE_LISTS]; ["base64encode($(repr(text)))" for text in RAW_TEXTS]; "base64encode(codeunits(\"abcd\"))"; ["shell_split($(repr(command)))" for command in COMMANDS];
                        ["rsplit($(repr(text)), ':'$options)" for text in SPLIT_TEXTS for options in ("", "; limit = 1", "; limit = 2", "; limit = 3", "; keepempty = false", "; limit = 2, keepempty = false")]]

@testset "bytes and texts in another form" begin
    @test compare_encodings(write_body.(ENCODING_CALLS)) == []
end
