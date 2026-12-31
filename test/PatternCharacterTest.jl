# Each character has the classes and the other cases in a regular expression of the library that it has in stock Julia.

load_helpers("PatternLibrary")

const CHARACTER_PROGRAM = """
    # The places where the answer of each class changes, for the characters from a code on.
    function run_classes(text::String)::String
        first = parse(Int, text)
        classes = Regex[]
        for class in ["\\\\w", "\\\\d", "\\\\s", "[[:alpha:]]", "[[:upper:]]", "[[:lower:]]", "[[:alnum:]]", "\\\\R"]
            push!(classes, make_expression(class, ""))
        end
        answers = fill(false, length(classes))
        results = String[]
        for code in first:(first + 32767)
            if code <= 1114111 && !(code >= 55296 && code <= 57343)
                character = string(Char(code))
                for (index, class) in enumerate(classes)
                    if occursin(class, character) != answers[index]
                        answers[index] = !answers[index]
                        push!(results, string(code, " ", index))
                    end
                end
            end
        end
        return join_texts(results, ",")
    end
    # For each character of the first part, the characters of the second part that are the same without the case.
    function run_cases(text::String)::String
        parts = split(text, '\\x01')
        others = String(parts[2])
        results = String[]
        for character in parts[1]
            texts = String[]
            for found in eachmatch(make_expression(string(character), "i"), others)
                push!(texts, String(found.match))
            end
            push!(results, join_texts(texts, ""))
        end
        return join_texts(results, " ")
    end
    """

@testset "each character has the classes and the cases of stock Julia" begin
    program = compile_program(string(PATTERN_LIBRARY, TEXT_FUNCTIONS, MAKE_EXPRESSION, CHARACTER_PROGRAM); starts = RUN_FUNCTIONS)
    cased = filter(character -> isvalid(character) && (lowercase(character) != character || uppercase(character) != character), Char(0):Char(0x10ffff))
    calls = [["run_classes" => string(first) for first in 0:32768:1114111]; ["run_cases" => join(part) * "\1" * join(cased) for part in Iterators.partition(cased, 200)]]
    @test find_differences(program, string(TEXT_FUNCTIONS, MAKE_EXPRESSION, CHARACTER_PROGRAM), calls; time_limit = 60.0) == []
end
