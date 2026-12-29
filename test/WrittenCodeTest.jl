# `parse_written_code`, the parser of Giulia for the text as it was written: the trees are those of the parser of Julia, with the comments and with the statements that are not in the language.

load_helpers("JuliaCode", "CodeTexts", "WrittenCode")

"The text without some of its letters, or with other letters in it."
function change_text(random, text)
    letters = collect(text)
    place = rand(random, 1:(length(letters) + 1))
    return string(String(letters[1:(place - 1)]), rand(random, ("", "(", ")", "]", "end", " # c", "\n", ";", "\"", ",", " a", "= ", "#= c =#")), String(letters[min(end + 1, place + rand(random, 0:2)):end]))
end

@testset "parse_written_code gives the tree of Meta.parseall" begin
    for texts in (CODE_TEXTS, STATEMENT_TEXTS, WRITTEN_TEXTS)
        @test compare_written_codes(texts) == (; same = length(texts), rejected = 0, wrong = 0, different = 0)
    end
    random = MersenneTwister(17)
    result = compare_written_codes([make_random_statements(random) for _ in 1:600])
    @test result.different == 0 && result.same > 300
end

@testset "parse_written_code keeps the comments and the statements that are not in the language" begin
    @test compare_written_codes(COMMENT_TEXTS) == (; same = 84, rejected = 15, wrong = 8, different = 0)
    # Each text that a random change broke keeps its letters.
    random = MersenneTwister(18)
    result = compare_written_codes([change_text(random, rand(random, [CODE_TEXTS; STATEMENT_TEXTS; WRITTEN_TEXTS; COMMENT_TEXTS])) for _ in 1:600])
    @test result.different == 0 && result.wrong > 100
end
