# The texts for `EncodingFunctionTest` and `EscapeFunctionTest`, and the comparison with stock Julia. The process of one file with all checks needs more memory than a file can have.

load_helpers("LibraryCalls")

const ENCODING_HEAD = "using Base64\nusing Base: escape_nul, escape_raw_string, need_full_hex, shell_split\n"

const RAW_TEXTS = [raw"abc", raw"a\b", raw"a\"b", raw"a\\\"b", raw"a\\", "\\", "\"", "", "é\\\"€"]

compare_encodings(bodies) = compare_bodies(CALL_LIBRARY * read_groups("codeunits.gl", "encoding.gl"), "", bodies; julia_head = ENCODING_HEAD)
