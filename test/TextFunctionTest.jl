# The functions of the library for a text that give its bytes, its lines and its parts: `codeunits`, `chomp`, `isvalid`, `eachsplit`, `pairs` and `sizeof`. Stock Julia runs the same calls with its own functions. It writes the name of its module before the type `CodeUnits`.

load_helpers("LibraryCalls")

# Among the texts are the ends of a line, the limits of UTF-8 and bytes that are no character. A part of a text has another type, so it has a list of its own.
const TEXT_LISTS = ["""["", "abc", "a,b,,c,", "a é\\n\\xff \\xc3\\r\\n", "\\n", "\\r\\n", "ab\\r", "\\xed\\xa0\\x80", "\\xf4\\x90\\x80\\x80", "\\xe0\\x80\\x80", "\\xf0\\x9f\\x98\\x80", "\\xc0\\x80", " x  y "]""",
                    """[SubString("xaé€😀,y", 2), SubString("a,b\\r\\nc\\r\\n", 3), SubString("abc", 2, 1)]"""]
const SPLIT_CALLS = ["eachsplit(text, $separator$options)" for separator in ("','", "\",\"", "\"\"", "isspace", "\"\\r\\n\"") for options in ("", "; limit = 2", "; keepempty = false", "; limit = 1, keepempty = false")]
const TEXT_CALLS = [["collect($call)" for call in SPLIT_CALLS];
                    ["codeunits(text)", "length(codeunits(text))", "codeunits(text) == UInt8[97, 98, 99]", "UInt8[97, 98, 99] == codeunits(text)", "collect(codeunits(text))", "sizeof(codeunits(text))", "chomp(text)", "isvalid(text)", "sizeof(text)",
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
const COUNT_BODIES = [["return string($(join(("repeat($text, $count), \"|\"" for count in ("true", "false", "UInt8(3)", "Int32(2)", "Int32(0)", "UInt64(2)", "open_count(Int16(3))", "open_count(2)")), ", ")))" for text in ("\"ab\"", "SubString(\"xé\", 2)", "'é'", "\"\"")];
                      "return repeat(\"ab\", Int8(-1))"; "return repeat('a', open_count(-1))"]
"The texts without the module of a type."
forget_differences(text) = replace(text, "Base.CodeUnits" => "CodeUnits")
const CHARACTER_CALLS = ["'a' in \"plan\""; "'x' in \"plan\""; "'é' in SubString(\"café\", 2)"; "'a' in \"\""; "'a' in 'a'"; "'a' in 'b'"; "Any['a'][1] in Any[\"abc\"][1]"; "count(character -> character in \"an\", \"plan\")";
    ["string(ismalformed(first($text)), isoverlong(first($text)))" for text in ["String(UInt8[$bytes])" for bytes in ("0x61", "0xc3, 0xa9", "0xff", "0x80", "0xc3", "0xc0, 0x80", "0xc1, 0xbf", "0xc0", "0xe0, 0x80, 0x80", "0xe0, 0xa0, 0x80", "0xe0, 0x80", "0xe2, 0x82", "0xed, 0xa0, 0x80", "0xf0, 0x80, 0x80, 0x80", "0xf0, 0x90, 0x80, 0x80", "0xf4, 0x90, 0x80, 0x80", "0xf8")]];
    ["isvalid(Char, $number)" for number in (-1, 0, 65, 55295, 55296, 57343, 57344, 1114111, 1114112)];
                         ["isvalid(Char, $type($number))" for type in ("UInt32", "Int32") for number in (0, 65, 55295, 55296, 57343, 57344, 1114111, 1114112)]; "isvalid(Char, UInt8(255))"; "isvalid(Char, UInt32(4294967295))"]

# `contains`, `startswith` and `endswith` with one value give a function, and `eachindex` gives the places of the characters.
const SEARCH_CALLS = [["contains(text, $part)" for part in ("\"b\"", "'b'", "\"\"", "SubString(\"xb\", 2)")];
                      ["$name($part)(text)" for name in ("contains", "startswith", "endswith") for part in ("\"a\"", "'c'", "\"\"", "SubString(\"xa\", 2)")];
                      ["filter($name($part), [\"abc\", string(text), \"cba\", \"\"])" for name in ("contains", "startswith", "endswith") for part in ("\"a\"", "'c'")]]
# The search for one character, which compares bytes: from each place of each text, with characters of one byte and of more bytes, and with bytes that are no character.
const CHARACTER_SEARCH_BODIES = ["""
    result = ""
    for text in $texts
        for character in [',', 'b', '\\n', '\\x00', 'é', '€', '😀', '\\xff', '\\xc3', '\\x80', '\\xbf']
            for place in -1:12
                try
                    found = (findnext(==(character), text, place), findnext(isequal(character), text, place), findnext(character, text, place))
                    result = string(result, found, " ")
                catch exception
                    result = string(result, nameof(typeof(exception)), " ")
                end
            end
            result = string(result, findfirst(character, text), ";")
        end
    end
    return result""" for texts in TEXT_LISTS]
# The split at one character, which compares bytes too: the same characters, with a limit and without the empty parts.
const CHARACTER_SPLIT_BODIES = ["""
    result = ""
    for text in $texts
        for character in [',', 'b', '\\n', '\\x00', 'é', '€', '😀', '\\xff', '\\xc3', '\\x80', '\\xbf']
            for limit in 0:3
                result = string(result, split(text, character; limit), split(text, character; limit, keepempty = false), " ")
            end
        end
    end
    return result""" for texts in TEXT_LISTS]
"The lines of a part of a large text. A search that copies the rest of the text for each line does not end in the time of this file."
const LARGE_PART_BODY = """
    part = SubString(repeat("a\\n", 1000000), 3)
    count = 0
    for line in eachsplit(part, '\\n')
        count += ncodeunits(line)
    end
    return string(count)"""
const INDEX_CALLS = ["collect(eachindex(text))", "length(eachindex(text))", "first(eachindex(text))", "last(eachindex(text))"]

"The characters that `isprint` knows, for the code points of the first two planes, for some of the last ones, and for bytes that are no character."
const PRINT_BODY = """
    result = UInt8[]
    for code in vcat(collect(0:131071), collect(917504:918015), [1114109, 1114110, 1114111])
        kind = 48
        if isprint(Char(code))
            kind = 49
        end
        push!(result, UInt8(kind))
    end
    for character in "\\xff\\xc0\\x80\\xe2\\x82a\\xc1\\x81\\xe0\\x82\\x81"
        push!(result, codeunit(string(isprint(character)), 1))
    end
    return String(copy(result))"""

"A loop over the places of a text of a known and of an open type."
const INDEX_BODY = """
    result = ""
    for text in Any["", "aé€😀", SubString("xé\\xff", 2)]
        for place in eachindex(text)
            result = string(result, place, text[place], " ")
        end
    end
    for place in eachindex("é€")
        result = string(result, place + 1)
    end
    return result"""

# Whether an output has a key. An output that is no `IOContext` has none.
const OUTPUT_TEXT = """
    struct OwnOutput <: IO
        bytes::Vector{UInt8}
    end
    function Base.write(output::OwnOutput, byte::UInt8)::Int
        push!(output.bytes, byte)
        return 1
    end
    function open_value(value)::Any
        return value
    end
    # Each pair of an output, the newest first. The same key can be there more than once.
    function list_pairs(io::IOContext)::String
        text = ""
        for (key, value) in io.dict
            text = string(text, key, "=", value, ";")
        end
        return text
    end
    function list_open_pairs(io::IO)::String
        if io isa IOContext
            count = 0
            for pair in io.dict
                count += 1
                pair[1] === :limit && break
            end
            return string(list_pairs(io), count)
        end
        return "no keys"
    end
    # As `show_circular` of Julia: the outputs around a value hold the lists that show it.
    function finds_circle(io::IOContext, value)::Bool
        depth = 1
        for (key, shown) in io.dict
            if key === :SHOWN_SET
                if shown === value
                    print(io, "#= circular reference @-\$depth =#")
                    return true
                end
                depth += 1
            end
        end
        return false
    end
    function show_nested(io::IO, list::Vector{Any})::Nothing
        output = IOContext(io)
        if finds_circle(output, list)
            return nothing
        end
        inner = IOContext(output, :SHOWN_SET => list)
        print(inner, "[")
        for item in list
            if item isa Vector{Any}
                show_nested(inner, item)
            else
                print(inner, item)
            end
            print(inner, ",")
        end
        print(inner, "]")
        return nothing
    end
    function make_circle(depth::Int)::Vector{Any}
        list = Any[0]
        inner = list
        for number in 1:depth
            inner = Any[number, inner]
        end
        push!(list, inner)
        return list
    end
    function make_twins()::Vector{Any}
        twin = Any[1, 2]
        return Any[twin, twin, Any[twin]]
    end
    # The value of the key is the output that the new one writes to.
    function hold_output(io::IO)::IO
        return IOContext(io, :limit => io)
    end
    function list_keys(io::IO)::String
        return string(haskey(io, :compact), haskey(io, :limit), haskey(io, :color), haskey(io, open_value(:compact)), haskey(open_value(io), :limit))
    end
    """
const KEY_CALLS = [["list_keys($io)" for io in ("IOBuffer()", "OwnOutput(UInt8[])", "IOContext(IOBuffer())", "IOContext(OwnOutput(UInt8[]), :limit => 1)", "IOContext(IOBuffer(), :compact => false)", "IOContext(IOBuffer(), :compact => nothing, :limit => true)",
                                                "IOContext(IOContext(IOBuffer(), :color => true), :compact => true)", "IOContext(IOBuffer(), IOContext(IOBuffer(), :limit => false))",
                                                "hold_output(IOBuffer())", "hold_output(OwnOutput(UInt8[]))", "hold_output(IOContext(IOBuffer(), :color => nothing))")]; "list_pairs(IOContext(IOContext(IOBuffer(), :SHOWN_SET => 1), :SHOWN_SET => 2))"; "list_pairs(IOContext(IOBuffer()))"; "list_pairs(IOContext(IOContext(IOBuffer(), :a => nothing, :b => [1]), :a => 'x', :typeinfo => Int))";
             "list_pairs(IOContext(IOBuffer(), IOContext(IOContext(IOBuffer(), :limit => 1), :limit => 2)))"; "list_open_pairs(IOContext(IOBuffer(), :a => 1, :limit => 2, :b => 3))"; "list_open_pairs(IOBuffer())"; "list_open_pairs(OwnOutput(UInt8[]))";
             ["sprint(show_nested, $list)" for list in ("make_circle(0)", "make_circle(1)", "make_circle(2)", "make_circle(5)", "make_twins()", "Any[]")]]

# `printstyled` with each color, each style and the other values that Julia permits, and with an output that has no colors.
const STYLE_TEXT = """
    struct Torn
        size::Int
    end
    function Base.show(io::IO, torn::Torn)
        print(io, "a\\n")
        error("torn")
    end
    function style_values(write_values::Function, context)::String
        buffer = IOBuffer()
        try
            write_values(IOContext(buffer, :color => context))
        catch exception
            print(buffer, "; ", typeof(exception))
        end
        return String(take!(buffer))
    end
    """
const STYLE_COLORS = [":black", ":red", ":green", ":yellow", ":blue", ":magenta", ":cyan", ":white", ":light_black", ":light_red", ":light_green", ":light_yellow", ":light_blue", ":light_magenta", ":light_cyan", ":light_white",
                      ":normal", ":default", ":nothing", ":bold", ":italic", ":underline", ":blink", ":reverse", ":hidden", ":other", "0", "7", "255", "256", "-1", "open_value(:red)", "open_value(12)"]
const STYLE_OPTIONS = ["bold = true", "italic = true, bold = true", "underline = true, blink = true", "reverse = true, hidden = true", "bold = true, italic = true, underline = true, blink = true, reverse = true, hidden = true"]
const STYLE_CALLS = [["style_values(io -> printstyled(io, \"ab\", 1; color = $color), true)" for color in STYLE_COLORS];
                     ["style_values(io -> printstyled(io, \"ab\"; $options), true)" for options in STYLE_OPTIONS];
                     ["style_values(io -> printstyled(io, \"ab\"; color = $color, $options), true)" for color in (":bold", ":italic", ":hidden", ":red", ":nothing") for options in STYLE_OPTIONS];
                     ["style_values(io -> printstyled(io, $values; color = :red, bold = true), $context)" for context in ("true", "false", "1", "nothing")
                      for values in ("\"\"", "\"\\n\"", "\"a\\n\\nb\\n\"", "'\\n', 1.5, :a", "[1, 2], nothing", "String(UInt8[0x61, 0xff, 0x0a, 0xc3])", "Torn(1)", "open_value(\"é\")")];
                     ["style_values(io -> printstyled(io), true)", "sprint(io -> printstyled(io, 1.23456789; color = :red); context = :compact => true)", "string(printstyled(IOBuffer(), 1))"]]

# A `Ref` without a value, and the same one after a write. Stock Julia has another word for the type, so the texts start at the braces.
const REFERENCE_BODY = """
    reference = Ref{String}()
    empty = sprint(show, reference)
    reference[] = "a"
    filled = sprint(show, reference)
    return string(empty[findfirst('{', empty):end], " ", filled[findfirst('{', filled):end])"""

@testset "the bytes, the lines and the parts of a text" begin
    bodies = [[write_text_body(call, texts) for call in TEXT_CALLS for texts in TEXT_LISTS]; write_body.([BYTE_CALLS; CHARACTER_CALLS]); COUNT_BODIES; PLACE_BODIES; LARGE_PART_BODY]
    @test compare_bodies(CALL_LIBRARY * read_groups("codeunits.gl", "eachsplit.gl"), "function open_count(count::Integer)::Integer\n    return count\nend\n", bodies; julia_head = "using Base: ismalformed, isoverlong\n", forget = forget_differences) == []
end

@testset "the search with a function that waits for its text, the places of a text, the keys and the styles of an output, and the text of a `Ref`" begin
    bodies = [[write_text_body(call, texts) for call in [SEARCH_CALLS; INDEX_CALLS] for texts in TEXT_LISTS]; CHARACTER_SEARCH_BODIES; CHARACTER_SPLIT_BODIES; INDEX_BODY; PRINT_BODY; REFERENCE_BODY; write_body.([KEY_CALLS; STYLE_CALLS])]
    @test compare_bodies(CALL_LIBRARY, OUTPUT_TEXT * STYLE_TEXT, bodies) == []
end
