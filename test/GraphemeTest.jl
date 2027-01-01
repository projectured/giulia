# `isgraphemebreak!` says where a new letter of a text starts, as a person sees it. Stock Julia runs the same calls, and its states must be the same too.

load_helpers("LibraryCalls")

using Random: Xoshiro

const GRAPHEME_LIBRARY = CALL_LIBRARY * read_groups("grapheme.gl")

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

@testset "isgraphemebreak! gives the results and the states of Julia" begin
    random = Xoshiro(59020)
    classes = choose_grapheme_characters(random, 6)
    @test length(classes) > 15
    # Each code point behind a letter, and series of characters of each class. A program can also start with the state 1 behind a letter of ASCII.
    bodies = ["return string([add_up_breaks(first, min(first + 4095, 0x10ffff)) for first in $first:4096:$(min(first + 0xffff, 0x10ffff))])" for first in 0:0x10000:0x10ffff]
    for start in (0, 1, 1, 0, 0, 0)
        series = ["describe_breaks([Char(code) for code in $([rand(random, rand(random, classes)) for _ in 1:12])], $start)" for _ in 1:150]
        push!(bodies, "return join([$(join(series, ", "))], \"\\n\")")
    end
    push!(bodies, "return describe_breaks(collect($(repr(GRAPHEME_TEXT))), 0)")
    @test compare_bodies(GRAPHEME_LIBRARY, GRAPHEME_FUNCTIONS, bodies; julia_head = "using Base.Unicode: isgraphemebreak!\n") == []
end
