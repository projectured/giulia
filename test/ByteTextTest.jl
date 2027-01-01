# `String(bytes)`, which takes the bytes out of the array. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const BYTE_TEXT = """
mutable struct Page
    bytes::Vector{UInt8}
    count::Int
end

struct Sheet
    bytes::Vector{UInt8}
end

function make_bytes(text::String)::Vector{UInt8}
    bytes = UInt8[]
    for index in 1:ncodeunits(text)
        push!(bytes, codeunit(text, index))
    end
    return bytes
end

function empty_bytes(bytes::Vector{UInt8})
    return String(bytes)
end

function empty_open(value::Any)
    return String(value)
end

function empty_choice(value::Union{String,Vector{UInt8}})
    return String(value)
end

function empty_two(bytes::Vector{UInt8})
    first = String(bytes)
    middle = length(bytes)
    push!(bytes, UInt8(65))
    return string(first, middle, String(bytes), length(bytes), isempty(String(bytes)))
end

# The loop asks for the length again in each pass.
function empty_in_loop(bytes::Vector{UInt8})
    texts = String[]
    place = 1
    while place <= length(bytes)
        if bytes[place] == UInt8(98)
            push!(texts, String(bytes))
            push!(bytes, UInt8(99))
        end
        place = place + 1
    end
    return string(texts, bytes)
end

function empty_field(page::Page)
    text = String(page.bytes)
    return string(text, length(page.bytes), page.count)
end

function read_after(bytes::Vector{UInt8})
    text = String(bytes)
    try
        return string(text, bytes[1])
    catch exception
        return string(text, typeof(exception))
    end
end

function empty_shared(text::String)
    bytes = make_bytes(text)
    sheet = Sheet(bytes)
    pages = [Page(bytes, 1), Page(bytes, 2)]
    first = String(pages[2].bytes)
    push!(sheet.bytes, UInt8(66))
    return string(first, length(bytes), pages[1].bytes, String(sheet.bytes), bytes)
end

# The memory of many arrays goes into texts, so a search for free memory runs between them.
function empty_many(count::Int)
    texts = String[]
    bytes = UInt8[]
    for index in 1:count
        for step in 1:rem(index, 7)
            push!(bytes, UInt8(97 + rem(index + step, 26)))
        end
        if isodd(index)
            push!(texts, String(bytes))
        else
            push!(texts, empty_open(bytes))
        end
    end
    total = 0
    for text in texts
        total = total + ncodeunits(text)
    end
    return string(total, texts[1], texts[count], length(bytes))
end
"""

@testset "`String(bytes)` gives the text and empties the array, as in stock Julia" begin
    texts = ["", "a", "abc", "héllo wörld", "a longer text with more than sixteen bytes"]
    bodies = [write_body("$call(make_bytes($(repr(text))))") for call in ("empty_bytes", "empty_open", "empty_choice", "empty_two", "empty_in_loop", "read_after") for text in texts]
    append!(bodies, [write_body("empty_field(Page(make_bytes($(repr(text))), 3))") for text in texts])
    append!(bodies, [write_body("empty_shared($(repr(text)))") for text in texts])
    append!(bodies, write_body.(["empty_choice(\"abc\")", "empty_open(\"abc\")", "empty_open(:abc)", "empty_open(['a', 'b'])", "String(UInt8[])", "String(UInt8[226, 130])", "String(Any[UInt8[97, 98]][1])", "String([UInt8[97], UInt8[98]][2])",
                                 "empty_many(20000)"]))
    # A view of bytes and the value of `codeunits` are no `Vector`, so their text is a copy and the array keeps its bytes.
    append!(bodies, write_body.(["String(view(make_bytes(\"abcdef\"), 2:3))", "String(view(make_bytes(\"abc\"), 1:0))", "String(view(make_bytes(\"abcdef\"), [3, 1]))", "String(view(codeunits(\"héllo\"), 2:4))", "String(codeunits(\"héllo\"))",
                                 "String(codeunits(SubString(\"héllo\", 2)))", "String(Any[view(make_bytes(\"abc\"), 1:2)][1])", "String(Any[codeunits(\"abc\")][1])"]))
    push!(bodies, "bytes = make_bytes(\"abc\")\n part = String(view(bytes, 1:2))\n return string(part, bytes)")
    @test compare_bodies(string(CALL_LIBRARY, "\n", read_groups("codeunits.gl")), BYTE_TEXT, bodies) == []
end

@testset "the facts of a function say that `String(bytes)` changes the array" begin
    find_messages(declared, body) = last.(find_errors(ask_about("function f(bytes::Vector{UInt8})\n declares($declared)\n return $body\nend")))
    @test only(find_messages("!writes", "String(bytes)")) |> contains("!writes")
    @test find_messages("!writes", "String(copy(bytes))") == []
    # A condition of a struct holds again after its array changed.
    program = compile_program("""
        struct Word
            bytes::Vector{UInt8}
        end
        maintains(Word, word -> length(word.bytes) > 0)
        function empty_word(text::String)
            word = Word([codeunit(text, 1)])
            return String(word.bytes)
        end
        """; safety_level = 2)
    @test only(run_calls(program, ["empty_word" => "a"])).outcome != Giulia.passed
end
