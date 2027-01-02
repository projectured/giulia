# `isgraphemebreak!` says where a new letter of a text starts, as a person sees it, and `normalize` gives two texts that look the same the same characters. Stock Julia runs the same calls, and the states
# of `isgraphemebreak!` must be the same too.

load_helpers("LibraryCalls")

using Random: Xoshiro
using Unicode: normalize

# All calls of this file are in one program, because each compile of the library needs much time.
const GRAPHEME_LIBRARY = CALL_LIBRARY * read_groups("codeunits.gl", "grapheme.gl", "normalform.gl")

const GRAPHEME_FUNCTIONS = """
    # The results and the states between the characters of a text.
    function describe_breaks(characters::Vector{Char}, start::Int)::String
        state = Ref(Int32(start))
        parts = String[]
        for place in 2:length(characters)
            is_break = isgraphemebreak!(state, characters[place - 1], characters[place])
            push!(parts, string(is_break ? "|" : "-", state[]))
        end
        return join(parts, " ")
    end
    # One number for the results and the states behind a letter and each code point of a range.
    function add_up_breaks(first::Int, last::Int)::Int
        sum = 0
        for code in first:last
            state = Ref(Int32(0))
            is_break = isgraphemebreak!(state, 'a', Char(code))
            sum = (sum * 31 + 2 * Int(state[]) + Int(is_break)) % 1000000007
        end
        return sum
    end
    """

"A text with each character that belongs to the letter before it in another way: an accent, the parts of a Korean syllable, two flags, a family, a sign of India, and bytes that are no character."
const GRAPHEME_TEXT = "ae\u0301\r\n\u200bo\u0308\u0323\u1100\u1161\u11a8\uac00\uac01\u11a8\U0001f1ed\U0001f1fa\U0001f1e9\U0001f1ea\U0001f1eb\U0001f468\u200d\U0001f469\U0001f3fd\u200d\U0001f467a\u200d\U0001f467\u0915\u094d\u0937\u0915\u094d\u200d\u0937\u0903\u0600b\xff\xc0e\u0301\xe2\x82"

"The characters of each class of Julia, with at most `count` of them, from the state behind a letter."
function choose_grapheme_characters(random, count)
    classes = Dict{Int32,Vector{Int}}()
    for code in 0:0x10ffff
        state = Ref(Int32(0))
        Base.Unicode.isgraphemebreak!(state, 'a', Char(code))
        push!(get!(classes, state[], Int[]), code)
    end
    return [[rand(random, codes) for _ in 1:count] for (_, codes) in sort!(collect(classes); by = first)]
end

"Each code point behind a letter, and series of characters of each class. A program can also start with the state 1 behind a letter of ASCII."
function make_grapheme_bodies(random, classes)
    bodies = ["return string([add_up_breaks(first, min(first + 4095, 0x10ffff)) for first in $first:4096:$(min(first + 0xffff, 0x10ffff))])" for first in 0:0x10000:0x10ffff]
    for start in (0, 1, 1, 0, 0, 0)
        series = ["describe_breaks([Char(code) for code in $([rand(random, rand(random, classes)) for _ in 1:12])], $start)" for _ in 1:150]
        push!(bodies, "return join([$(join(series, ", "))], \"\\n\")")
    end
    push!(bodies, "return describe_breaks(collect($(repr(GRAPHEME_TEXT))), 0)")
    return bodies
end

const FORM_FUNCTIONS = """
    # One number for the two forms of a letter with each code point of a range behind it.
    function add_up_forms(first::Int, last::Int)::Int
        sum = 0
        for code in first:last
            isvalid(Char, code) || continue
            text = string('e', Char(code), '\\u0323')
            for form in (:NFC, :NFD), byte in codeunits(normalize(text, form))
                sum = (sum * 31 + Int(byte)) % 1000000007
            end
        end
        return sum
    end
    # The forms of each line of a text.
    function write_forms(text::String)::String
        lines = String[]
        for line in split(text, '\\n')
            push!(lines, join((normalize(line, :NFC), normalize(line, :NFD), normalize(line; stripmark = true), normalize(line; stripmark = true, decompose = true)), ' '))
        end
        return join(lines, '\\n')
    end
    # The results for a text in bytes, or the errors.
    function try_forms(bytes::Vector{UInt8})::String
        text = String(bytes)
        return string(try_form(() -> normalize(text, :NFC)), try_form(() -> normalize(text, :NFD)), try_form(() -> normalize(text; compose = false)), try_form(() -> normalize(text; stripmark = true)))
    end
    function try_form(action::F)::String where {F}
        try
            value = action()
            return string(typeof(value), ' ', value, ';')
        catch exception
            return string(typeof(exception), ' ', sprint(showerror, exception), ';')
        end
    end
    """

"The ranges of Unicode that have characters. The halves of UTF-16 in them are no characters."
const FORM_RANGES = [0:4096:0x2ffff; 0xe0000]

"The characters that have parts, the last part of each one, and the characters with a class."
function list_form_characters()
    characters = filter(character -> isvalid(character) && normalize(string(character), :NFD) != string(character), Char.(0x80:0x2ffff))
    parts = unique!([last(normalize(string(character), :NFD)) for character in characters])
    marks = filter(character -> isvalid(character) && normalize(string('\u0345', character), :NFD) != string('\u0345', character) || character in '\u0300':'\u036f', Char.(0x80:0x2ffff))
    return characters, parts, marks
end

"Each character in a text, each two parts that can give a character, Korean parts, and random texts with marks in a wrong order behind letters that join with some of them."
function make_form_bodies(random, characters, parts, marks)
    syllables = '\uac00':'\ud7a3'
    bodies = ["return string([add_up_forms(first, first + 4095) for first in [$(join(ranges, ", "))]])" for ranges in Iterators.partition(Int.(FORM_RANGES), 12)]
    pairs = [string(normalize(chop(normalize(string(character), :NFD)), :NFC), last(normalize(string(character), :NFD))) for character in characters if !(character in syllables)]
    korean = [string(rand(random, '\u10ff':'\u1113'), rand(random, '\u1160':'\u1176'), rand(random, '\u11a6':'\u11c3')) for _ in 1:300]
    texts = [pairs; korean; [string(rand(random, syllables), rand(random, '\u11a6':'\u11c3')) for _ in 1:100]]
    pools = [collect('a':'z'), characters, parts, marks, marks, marks, collect('\u1100':'\u11ff')]
    append!(texts, [join(rand(random, rand(random, pools)) for _ in 1:rand(random, 2:8)) for _ in 1:10_000])
    return append!(bodies, ["return write_forms($(repr(join(lines, '\n'))))" for lines in Iterators.partition(texts, 1000)])
end

"Bytes that are no UTF-8, and each keyword with a text, with a part of it, and with a text of ASCII."
function make_option_bodies()
    bytes = [[0xff], [0x61, 0xcc], [0x61, 0xcc, 0x81], [0xed, 0xa0, 0x80], [0xc0, 0x80], [0xe0, 0x80, 0x80], [0xf4, 0x90, 0x80, 0x80], [0xf4, 0x8f, 0xbf, 0xbf], [0xe2, 0x82], [0xef, 0xbf, 0xbf], [0xf8, 0x88, 0x80, 0x80, 0x80], UInt8[], [0x61]]
    bodies = ["return string($(join(["try_forms(UInt8[$(join(one, ", "))])" for one in bytes], ", ")))"]
    options = ["", "; stable = true", "; compose = true", "; compose = false", "; decompose = true", "; compose = false, decompose = true", "; stripmark = true", "; stripmark = true, decompose = true", "; stripmark = true, compose = false",
               "; compat = true, compose = false", ", :NFC", ", :NFD", ", :NFX", ", :nfc"]
    for text in ("given", "SubString(given, 2)", "\"plain\"")
        push!(bodies, "given = \"xe\\u301\\u323 \\u1e69 \\u958 \\uac01\"\n    return string($(join(["try_form(() -> normalize($text$option))" for option in options], ", ")))")
    end
    return bodies
end

"The forms that the library does not have, each with a part of its message. Julia gives a text for them."
const MISSING_FORMS = ["return try_form(() -> normalize(text$call))" => message for (call, message) in (", :NFKC" => ":NFKC yet", ", :NFKD" => ":NFKD yet", "; compat = true" => "`compat = true` of `normalize` yet", "; casefold = true" => "`casefold = true` of `normalize` yet")]

@testset "isgraphemebreak! and normalize give the results of Julia" begin
    classes = choose_grapheme_characters(Xoshiro(59020), 6)
    @test length(classes) > 15
    characters, parts, marks = list_form_characters()
    @test length(characters) == 2081 + 11172 && length(marks) > 800
    bodies = [make_grapheme_bodies(Xoshiro(59021), classes); make_form_bodies(Xoshiro(59040), characters, parts, marks); make_option_bodies()]
    differences = compare_bodies(GRAPHEME_LIBRARY, GRAPHEME_FUNCTIONS * FORM_FUNCTIONS, [bodies; first.(MISSING_FORMS)]; julia_head = "using Base.Unicode: isgraphemebreak!\nusing Unicode: normalize\n")
    @test filter(difference -> first(difference) in bodies, differences) == []
    # Both rounds have the error for each missing form.
    missing_forms = filter(difference -> !(first(difference) in bodies), differences)
    @test first.(missing_forms) == repeat(first.(MISSING_FORMS), 2)
    @test all(contains(result[3], Dict(MISSING_FORMS)[body]) for (body, result) in missing_forms)
end
