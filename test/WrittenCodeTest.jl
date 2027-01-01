# `parse_written_code`, the parser of Giulia for the text as it was written: the trees are those of the parser of Julia, with the comments and with the statements that are not in the language.

load_helpers("JuliaCode", "CodeTexts", "WrittenCode")

"The text without some of its letters, or with other letters in it."
function change_text(random, text)
    letters = collect(text)
    place = rand(random, 1:(length(letters) + 1))
    return string(String(letters[1:(place - 1)]), rand(random, ("", "(", ")", "]", "end", " # c", "\n", ";", "\"", ",", " a", "= ", "#= c =#")), String(letters[min(end + 1, place + rand(random, 0:2)):end]))
end

const FUNCTION_BLOCKS = ["x + 1", "return x + 1", "y = x\n y + 1", "y = x\n return y + 1", "return", "", "let y = x\n y\n end", "# c\n x + 1", "@n x -> begin\n x\n end"]

"Each form of a function in code for a macro, with a block of one line and of many lines."
const FUNCTION_FORMS = [[head * block * "\n end" for head in ("x -> begin\n ", "() -> begin\n ", "(x::Int, y = 2) -> begin\n ", "function (x)\n ", "function (x, y = 2)\n ", "h(a) do x\n ", "h(a, b; k = 1) do x, y\n ", "h() do\n ") for block in FUNCTION_BLOCKS];
    ["x -> x + 1", "() -> 1", "(x, y = 2) -> x", "x -> return x", "x -> return", "x -> (y = x)", "x -> (y = x; y)", "x -> y -> x", "x -> let y = x\n y\n end", "x -> if x\n 1\n else\n 2\n end", "x -> @inbounds x[1]"]]

"Each form of a task in code for a macro, with a value and with a block of one line and of many lines."
const TASK_FORMS = [head * value for head in ("@async ", "Threads.@spawn ", "Threads.@spawn :default ") for value in ("g(x)", "begin\n g(x)\n end", "begin\n y = x\n g(y)\n end")]

"The places of a function in code for a macro, also in a `quote` and in a macro call in another one."
const FUNCTION_PLACES = [form -> "@m ($form) b", form -> "@m a $form", form -> "@m($form, b)", form -> "@m @n $form", form -> "@m @n($form, a) b", form -> "@m g($form, 1)", form -> "@m begin\n 1\n $form\nend",
    form -> "@m @inline ($form)", form -> "@m g(@inbounds($form), 1)", form -> "f(a) = :($form)", form -> "f(a) = quote\n $form\n 1\nend", form -> "f(a) = quote\n @m ($form) \$a\nend"]

"The text of a program as the printer of Giulia writes it."
function print_program(text)
    reading = CompilerInJulia.read_definitions(text, CompilerInJulia.make_names())
    isempty(reading.error_messages) || error("$text\n$(first(reading.error_messages))")
    return CompilerInJulia.print_definitions(reading)
end

@testset "a macro gets the tree of Julia for each form of a function and of a task, also from the printed text" begin
    # `@inline` and `@inbounds` take no task.
    texts = [[place(form) for place in FUNCTION_PLACES for form in FUNCTION_FORMS]; [place(form) for place in FUNCTION_PLACES for form in TASK_FORMS if !occursin("@in", place(form))]]
    printed = map(print_program, texts)
    @test compare_written_codes(texts).different == 0
    @test compare_written_codes(printed).different == 0
    @test filter(index -> drop_lines(Meta.parseall(texts[index])) != drop_lines(Meta.parseall(printed[index])), eachindex(texts)) == Int[]
    @test map(print_program, printed) == printed
end

@testset "a function in parentheses keeps its form behind a mark" begin
    forms = ["(function g(x)\n f1(x)\nend)", "(function g(x)\n return x\nend)", "(function g(x; size = 2)\n return x\nend)", "(function g(x)\n x\nend)", "(function g(x)\n return begin\n x\n end\nend)",
        "(function (x)\n return x\nend)", "((function (x)\n return x\nend))", "( # c\n function (x)\n return x\nend)", "(x -> x)", "(x) -> x", "(g(x) = x)"]
    places = ["|", "@n |", "f(1, |)", "a = |", "return |", "f(a) do x\n|\nend", "function f(a)\n|\nend"]
    texts = [replace(place, "|" => "$mark $form") for place in places for mark in ("@inline", "@inbounds") for form in forms]
    result = compare_written_codes(texts)
    @test result.different == 0 && result.wrong == 0 && result.same > 100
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
    @test compare_written_codes(COMMENT_TEXTS) == (; same = 94, rejected = 12, wrong = 8, different = 0)
    # Each text that a random change broke keeps its letters.
    random = MersenneTwister(18)
    result = compare_written_codes([change_text(random, rand(random, [CODE_TEXTS; STATEMENT_TEXTS; WRITTEN_TEXTS; COMMENT_TEXTS])) for _ in 1:600])
    @test result.different == 0 && result.wrong > 100
end
