# Random methods and random questions about them: `applicable(f, values...)`, `hasmethod(f, Tuple{T...})` and `which(f, Tuple{T...}).sig`, with a function and values that only the run knows or that the
# text has. Each answer is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LibraryCalls")

const QUESTION_LIBRARY = CALL_LIBRARY * "\n" * read_groups("method.gl")

# The types of the arguments of the random methods, with values that fit some of them. A `Tuple` with a union and a method with one type parameter at two places have no answer in the language yet.
# The language has no `Box{<:Item}` as a value yet, so no question has it.
const ASKED_TYPES = ["Any", "Int", "String", "Real", "Item", "Small", "Large", "Box", "Box{Int}", "Vector", "Vector{Int}", "AbstractVector", "Function", "typeof(hide)", "Nothing", "Tuple{Int,Int}",
                     "Tuple", "Type", "Type{Small}", "Type{Int}"]
const TAKEN_TYPES = [ASKED_TYPES; "Box{<:Item}"; "Type{<:Item}"; "Union{Int,String}"; "Union{Nothing,Item}"; "T"; "Box{T}"; "Vector{T}"; "Type{T}"]
const ASKED_VALUES = ["1", "2.5", "\"a\"", "Small()", "Large(1)", "Box(1)", "Box(Small())", "Box(\"a\")", "[1]", "[\"a\"]", "Any[1]", "hide", "nothing", "(1, 2)", "(1, \"a\")", "Small", "Item", "Int", "Vector"]
const ITEM_PROGRAM = """
    abstract type Item end
    struct Small <: Item end
    struct Large <: Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    function hide(value)::Any
        return value
    end
    """

"Functions with random methods, and random questions about them. Each question has its function and its values as values that only the run knows, or as the text has them."
function make_random_questions(seed; function_count = 10, question_count = 14)
    random = MersenneTwister(seed)
    text, questions = ITEM_PROGRAM, String[]
    for index in 1:function_count
        name = "pick_$index"
        signatures = Set{Vector{String}}()
        for place in 1:rand(random, 1:5)
            types = rand(random, TAKEN_TYPES, rand(random, 1:2))
            count(contains(r"\bT\b"), types) > 1 && continue
            # `Box` and `Box{T}` have the same values, and the second definition takes the place of the first one.
            signature = [replace(type, r"^(Box|Vector|Type)\{T\}$" => s"\1", r"^T$" => "Any") for type in types]
            signature in signatures && continue
            push!(signatures, signature)
            arguments = join(("part_$part::$type" for (part, type) in enumerate(types)), ", ")
            has_parameter = any(contains(r"\bT\b"), types)
            text *= "function $name($arguments)$(has_parameter ? " where {T}" : "")\n    return $place\nend\n"
        end
        for _ in 1:question_count
            called = rand(random, (name, "hide($name)"))
            values = rand(random, ASKED_VALUES, rand(random, 1:2))
            types = rand(random, ASKED_TYPES, rand(random, 1:2))
            push!(questions, "applicable($called, $(join((rand(random, Bool) ? "hide($value)" : value for value in values), ", ")))")
            push!(questions, "hasmethod($called, Tuple{$(join(types, ","))})")
            push!(questions, "which($name, Tuple{$(join(types, ","))}).sig")
        end
    end
    return text, unique(questions)
end

# The language shows the type of a signature without a `where`: `Tuple{typeof(pick),Box}` for `Tuple{typeof(pick),Box{T}} where {T}`, and `Type{<:Item}` for `Type{var"#T1"} where var"#T1"<:Item`.
drop_parameter(text) = replace(replace(text, r"\{var\"(#\w+)\"\} where var\"\1\"<:(\w+)" => s"{<:\2}"), " where T" => "", "{T}" => "", r"\bT\b" => "Any")

const TUPLE_QUESTION = "a `hasmethod` or a `which` for the type of a tuple is not in the language yet"

@testset "random methods have the answers of Julia, seed $seed" for seed in 1:4
    methods, questions = make_random_questions(seed)
    text, runs = make_call_program(methods, ["string($question)" for question in questions])
    program = ask_about(QUESTION_LIBRARY * text)
    @test find_errors(program) == []
    differences = [(questions[parse(Int, chopprefix(name, "run_"))], drop_parameter(expected[2]), result.text) for ((name, _), expected, result) in find_differences(compile_program(program), text, runs)]
    refused = count(((_, _, found),) -> found == TUPLE_QUESTION, differences)
    @test [(question, expected, found) for (question, expected, found) in differences if expected != found && found != TUPLE_QUESTION] == []
    # The questions without an answer are few.
    @test refused <= length(questions) ÷ 20
end
