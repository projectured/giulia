# The count of the characters of a text, compared with stock Julia: for a text of each form, also with wrong bytes, for a value whose type only the run knows, and for
# `length` as a value.

load_helpers("LanguageRun", "LanguageText")

const TEXT_LENGTH_PROGRAM = TEXT_FUNCTIONS * """
    struct Named
        name::AbstractString
        value::Any
    end
    function list_words(text::String)
        return ["", "a", "abc", "é", "aéb", "→", "a→→", "😀", "😀a😀", "né\\n\\t\\"\\\$", text]
    end
    @noinline function hide(value)
        return value
    end
    @noinline function hide_text(text::String)::AbstractString
        return text
    end
    function find_name(count::Int)::Union{Nothing,String}
        if count > 2
            return nothing
        end
        return "né"
    end
    function count_by_loop(text::String)
        count = 0
        for character in text
            count = count + 1
        end
        return count
    end
    function count_all(count::F, texts::Vector)::Vector{Any} where {F}
        counts = Any[]
        for text in texts
            push!(counts, count(text))
        end
        return counts
    end
    function count_open(value)
        return length(value)
    end
    function shorten(text::String, most::Int)::Int
        requires(length(text) >= 0)
        provides(result -> result <= length(text))
        if length(text) < most
            return length(text)
        end
        return most
    end
    function count_or_fail(value)
        try
            return string(length(value))
        catch exception
            return string(exception isa MethodError)
        end
    end

    function run_words(text::String)
        texts = String[]
        for word in list_words(text)
            push!(texts, string(length(word), " ", length("\$word\$text"), " ", length(string(word, 1)), " ", ncodeunits(word)))
        end
        return join_texts(texts, ", ")
    end
    # Each text of four bytes from this list, which has the first and the last byte of each kind.
    function run_bytes(text::String)
        bytes = UInt8[1, 127, 128, 191, 192, 195, 223, 224, 239, 240, 247, 248, 255]
        sum = 0
        different = 0
        for first in bytes
            for second in bytes
                for third in bytes
                    for last in bytes
                        given = [first, second, third, last]
                        made = String(copy(given))
                        count = length(made)
                        sum = sum * 5 + count
                        if count != count_by_loop(made) || length(hide(made))::Int != count
                            different = different + 1
                        end
                    end
                end
            end
        end
        return string(sum, " ", different)
    end
    function run_open(text::String)
        values = Any[text, "né", [1, 2, 3], (1, "a"), Any[], (a = 1, b = 2), "", (), [text, "b"]]
        texts = String[]
        for value in values
            push!(texts, string(length(value), " ", count_open(value), " ", count_or_fail(value)))
        end
        return join_texts(texts, ", ")
    end
    function run_no_length(text::String)
        return string(count_or_fail(nothing), " ", count_or_fail(:a), " ", count_or_fail(Named("a", 1)), " ", count_or_fail(text))
    end
    function run_abstract(text::String)
        named = Named(string(text, "→"), text)
        return string(length(named.name), " ", length(named.value), " ", length(hide_text(text)), " ", length(hide_text(text)) + 1)
    end
    function run_union(text::String)
        texts = String[]
        for count in [1, 3]
            name = find_name(count)
            if name === nothing
                push!(texts, "none")
            else
                push!(texts, string(length(name)))
            end
        end
        return join_texts(texts, " ")
    end
    function run_as_value(text::String)
        counts = count_all(length, [text, "né", "→"])
        count = length
        others = count_all(value -> length(value), Any[text, [1, 2]])
        return string(counts[1], " ", counts[2], " ", counts[3], " ", count(text), " ", others[1], " ", others[2])
    end
    function run_condition(text::String)
        return string(shorten(text, 2), " ", shorten("→→→", 2), " ", shorten("→", 2))
    end
    """

@testset "the length of a text is the count of its characters" begin
    names = ["run_words", "run_bytes", "run_open", "run_no_length", "run_abstract", "run_union", "run_as_value", "run_condition"]
    calls = [name => argument for name in names for argument in ("", "ab", "né→😀")]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(TEXT_LENGTH_PROGRAM, calls; settings...) == []
    end
end

@testset "the messages about `length`" begin
    find_messages(argument, statement) = find_errors(ask_about("function use($argument)\n    $statement\nend\n"))
    @test find_messages("text::String", "return length(text) + 1") == []
    @test find_messages("text::AbstractString", "return length(text) + 1") == []
    @test find_messages("letter::Char", "return length(letter)") == [("use(Char)", 2, "length needs an array or a text, letter gives Char")]
    @test find_messages("text::String", "return length(text) + \"a\"") == [("use(String)", 2, "`+` needs two numbers, it gets Int and String")]
end
