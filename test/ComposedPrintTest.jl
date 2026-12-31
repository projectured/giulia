# The text of the functions that `f ∘ g` and `!f` give: `repr`, `string` and `show` of random nested ones, with known and with open types. Stock Julia writes the same functions.

using Random

load_helpers("LibraryCalls")

const COMPOSED_LIBRARY = CALL_LIBRARY * read_groups("operator.gl", "trigonometry.gl")

const COMPOSED_TEXT = """
    function open_value(value)::Any
        return value
    end
    struct Add
        count::Int
    end
    function (add::Add)(number::Int)
        return number + add.count
    end
    """

"The expression of a random function from functions. A `!` stands before a function in parentheses, because `!sin ∘ cos` is `(!sin) ∘ cos`."
function write_function(random, depth)
    choice = depth == 0 ? 1 : rand(random, 1:6)
    choice <= 2 && return rand(random, ["uppercase", "first", "isnan", "sin", "isempty", "abs", "-", "+", "!", "==", "<", "in", "isa", "Add(2)"])
    choice == 3 && return "!($(write_function(random, depth - 1)))"
    return "($(write_function(random, depth - 1))) ∘ ($(write_function(random, depth - 1)))"
end

"The body that writes a function in four ways."
write_print_body(text) = "made = $text\nreturn string(repr(made), \"; \", made, \"; \", repr(open_value(made)), \"; \", sprint(show, open_value(made)), \"; \", (made, 1))"

@testset "a function from functions has the text of stock Julia" begin
    random = MersenneTwister(1)
    # `Add` is no `Function`, so `!` does not take its values.
    texts = ["uppercase ∘ first", "!isnan", "(-) ∘ sin", "cos ∘ (sin ∘ abs)", "!(cos ∘ !sin)", "cos ∘ sin ∘ abs", "(!) ∘ isnan", "(!) ∘ (sin ∘ cos)", "!!isempty ∘ first", "Add(2) ∘ abs", "abs ∘ Add(2)"]
    while length(texts) < 32
        text = write_function(random, 3)
        contains(text, r"∘|!\(") && !contains(text, "!(Add(2))") && push!(texts, text)
    end
    @test [first(string(difference), 700) for difference in compare_bodies(COMPOSED_LIBRARY, COMPOSED_TEXT, map(write_print_body, texts))] == []
end
