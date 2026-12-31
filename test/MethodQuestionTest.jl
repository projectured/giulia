# The questions about the methods of a function that only the run knows: `applicable(f, values...)`, `hasmethod(f, Tuple{T...})` of a function value, with a type that only the run knows or with the
# names of keywords, and `which(f, Tuple{T...}).sig`. Each call is compared with stock Julia.

load_helpers("CallComparison", "CaseComparison", "CaseServer", "LanguageRun", "LibraryCalls")

const QUESTION_LIBRARY = CALL_LIBRARY * "\n" * read_groups("method.gl")

const METHOD_PROGRAM = """
    abstract type Group end
    struct RenderGroup <: Group end
    struct OtherGroup <: Group end
    struct Target end
    struct Label
        name::String
        size::Int
    end
    struct Checked
        value::Int
        function Checked(value::Int)
            return new(value)
        end
        function Checked(name::String; scale::Int = 1)
            return new(ncodeunits(name) * scale)
        end
    end
    struct Empty end
    primitive type Kind 16 end
    struct Box{T}
        value::T
    end
    struct AtLeast
        least::Int
    end
    function (limit::AtLeast)(value::Int)
        return value >= limit.least
    end
    function (limit::AtLeast)(value::String, other)
        return false
    end
    function hide(value)::Any
        return value
    end
    function apply(target, group::Group)
        return 1
    end
    function apply(target::Target, group::RenderGroup)
        return 2
    end
    function make(::Type{T}) where {T}
        return nothing
    end
    function make(::Type{Target})
        return Target()
    end
    function many(first::Int, rest...)
        return 1
    end
    function many(first::Int, second::String)
        return 2
    end
    function pair(first::T, second::T) where {T<:Integer}
        return 1
    end
    function draw(value::Int; color::Symbol = :red, width::Int = 1)
        return 1
    end
    function draw(value::String; keywords...)
        return 1
    end
    function draw(value::Bool)
        return 1
    end
    function twice(first::Int, second)
        return 1
    end
    function twice(first, second::Int)
        return 2
    end
    function nothing_here(value::Vector{Int})
        return 1
    end
    function nothing_here(value::Vector)
        return 2
    end
    function preset(first::Int, second::Int = 2)
        return 1
    end
    struct Crate{T<:Group}
        value::T
    end
    function take_box(box::Box{T}) where {T}
        return 1
    end
    function take_box(box::Box{T}, value::T) where {T}
        return 2
    end
    function take_crate(crate::Crate{T}) where {T<:Group}
        return 1
    end
    function take_list(items::AbstractVector{T}) where {T}
        return 1
    end
    function take_numbers(items::Vector{T}) where {T<:Integer}
        return 1
    end
    const SIGNATURE = Tuple{typeof(apply), Any, Group}
    function has_empty(type)
        return hasmethod(type, Tuple{})
    end
    function has_names(type, names)
        return hasmethod(type, Tuple{}, names)
    end
    function has_for_type(f, type)
        return hasmethod(f, Tuple{Type{type}})
    end
    function has_for_value(f, value)
        return hasmethod(f, Tuple{typeof(value)})
    end
    function has_for_parameter(f, ::Type{T}) where {T}
        return hasmethod(f, Tuple{T})
    end
    function find_signature(target, group)
        return which(apply, Tuple{typeof(target), typeof(group)}).sig
    end
    function is_applied(target, group)
        return which(apply, Tuple{typeof(target), typeof(group)}).sig != Tuple{typeof(apply), Any, Group}
    end
    function find_make(::Type{T}) where {T}
        return which(make, Tuple{Type{T}}).sig
    end
    function find_make_of_value(type)
        return which(make, Tuple{Type{type}}).sig
    end
    """

const METHOD_CALLS = [
    "hasmethod(take_box, Tuple{Box})", "hasmethod(hide(take_box), Tuple{Box})", "hasmethod(hide(take_box), Tuple{Box{Int}})", "hasmethod(hide(take_box), Tuple{Box, Int})",
    "hasmethod(hide(take_box), Tuple{Box, Any})", "hasmethod(hide(take_box), Tuple{Box{Any}, Any})", "hasmethod(hide(take_crate), Tuple{Crate})", "hasmethod(hide(take_crate), Tuple{Box})",
    "hasmethod(hide(take_list), Tuple{Vector})", "hasmethod(hide(take_list), Tuple{AbstractVector})", "hasmethod(hide(take_numbers), Tuple{Vector})", "hasmethod(hide(take_numbers), Tuple{Vector{Int}})",
    "which(take_box, Tuple{Box}).sig == Tuple{typeof(take_box), Box}", "which(take_list, Tuple{Vector}).sig == Tuple{typeof(take_list), AbstractVector}",
    "applicable(apply, 1, RenderGroup())", "applicable(hide(apply), 1, RenderGroup())", "applicable(hide(apply), 1, 2)", "applicable(hide(apply), 1)", "applicable(hide(apply))",
    "applicable(apply, hide(Target()), hide(OtherGroup()))", "applicable(hide(many), 1)", "applicable(hide(many), 1, 2, 3, 4)", "applicable(hide(many), \"a\", 2, 3, 4)",
    "applicable(hide(many))", "applicable(hide(pair), 1, 2)", "applicable(hide(pair), 1, true)", "applicable(hide(pair), \"a\", \"b\")", "applicable(hide(twice), 1, 2)",
    "applicable(hide(twice), 1, \"a\")", "applicable(hide(twice), \"a\", \"b\")", "applicable(hide(nothing_here), [1, 2])", "applicable(hide(nothing_here), [\"a\"])",
    "applicable(hide(nothing_here), 1)", "applicable(hide(preset), 1)", "applicable(hide(preset), 1, 2)", "applicable(hide(preset), 1, 2, 3)", "applicable(hide(make), Target)",
    "applicable(hide(make), 1)", "applicable(hide(x -> x), 1)", "applicable(hide(x -> x), 1, 2)", "applicable(hide((x::Int, y) -> x), 1, 2)",
    "applicable(hide((x::Int, y) -> x), \"a\", 2)", "applicable(hide(() -> 1))", "applicable(hide(AtLeast(3)), 4)", "applicable(hide(AtLeast(3)), \"a\")",
    "applicable(hide((first, rest...) -> rest))", "applicable(hide((first, rest...) -> rest), 1)", "applicable(hide((first, rest...) -> rest), 1, 2, \"a\", 4)",
    "applicable(hide((first::Int, texts::String...) -> texts), 1, \"a\", \"b\")", "applicable(hide((first::Int, texts::String...) -> texts), 1, \"a\", 2)",
    "applicable(hide((first::Int, texts::String...) -> texts), \"a\")", "applicable(hide((rest...) -> rest))",
    "hasmethod(hide((first::Int, texts::String...) -> texts), Tuple{Int, String})", "hasmethod(hide((first::Int, texts::String...) -> texts), Tuple{Int, Int})",
    "applicable(hide(===), 1, \"a\")", "applicable(hide(!==), 1, 2)", "applicable(hide(isa), 1, Int)", "applicable(hide(<:), Int, Any)",
    "applicable(hide(apply), reinterpret(Kind, 0x0005), RenderGroup())", "applicable(hide(length), reinterpret(Kind, 0x0005))", "hasmethod(hide(apply), Tuple{Kind, RenderGroup})",
    "applicable(hide(AtLeast(3)), \"a\", 1)", "applicable(hide(Label), \"a\", 1)", "applicable(hide(Label), 1, \"a\")", "applicable(hide(Label), 1)",
    "applicable(hide(Checked), 1)", "applicable(hide(Checked), \"a\")", "applicable(hide(Checked), 1.5)", "applicable(hide(Empty))", "applicable(hide(Box), 1)",
    "applicable(hide(Box), 1, 2)", "applicable(hide(1), 2)", "applicable(hide(\"a\"))", "applicable(hide(length), [1, 2])", "applicable(hide(length), 1)",
    "applicable(hide(length), Target())", "applicable(hide(length), :a)", "applicable(hide(length), \"a\")", "applicable(hide(length), (1, 2))", "applicable(Checked, 1)",
    "applicable(Checked, \"a\")", "applicable(AtLeast(3), 4)", "hasmethod(apply, Tuple{Int, RenderGroup})", "hasmethod(hide(apply), Tuple{Int, RenderGroup})",
    "hasmethod(hide(apply), Tuple{Int, Group})", "hasmethod(hide(apply), Tuple{Int, Int})", "hasmethod(hide(apply), Tuple{Any, Any})", "hasmethod(hide(apply), Tuple{Int})",
    "hasmethod(hide(make), Tuple{Type{Target}})", "hasmethod(hide(make), Tuple{Type{Label}})", "hasmethod(hide(make), Tuple{Int})",
    "hasmethod(hide(draw), Tuple{Int}, (:color,))", "hasmethod(hide(draw), Tuple{Int}, (:color, :width))", "hasmethod(hide(draw), Tuple{Int}, (:height,))",
    "hasmethod(hide(draw), Tuple{Int}, ())", "hasmethod(hide(draw), Tuple{String}, (:height,))", "hasmethod(hide(draw), Tuple{Bool}, (:color,))",
    "hasmethod(hide(draw), Tuple{Bool}, ())", "hasmethod(hide(draw), Tuple{Symbol}, (:color,))", "hasmethod(draw, Tuple{Int}, (:color,))",
    "hasmethod(draw, Tuple{Int}, (:height,))", "has_empty(Empty)", "has_empty(Label)", "has_empty(Checked)", "has_empty(Box)", "has_empty(hide(Target))",
    "has_names(Empty, (:a,))", "has_names(Checked, (:scale,))", "hasmethod(hide(Checked), Tuple{String}, (:scale,))", "hasmethod(hide(Checked), Tuple{String}, (:other,))",
    "hasmethod(hide(Checked), Tuple{Int}, (:scale,))", "has_for_type(make, Target)", "has_for_type(make, Label)", "has_for_type(hide, Label)", "has_for_type(draw, Label)",
    "has_for_value(draw, 1)", "has_for_value(draw, 1.5)", "has_for_parameter(draw, Int)", "has_for_parameter(draw, Float64)", "hasmethod(hide(x -> x), Tuple{Int})",
    "hasmethod(hide((x::Int) -> x), Tuple{String})", "hasmethod(hide(AtLeast(3)), Tuple{Int})", "which(apply, Tuple{Int, RenderGroup}).sig",
    "which(apply, Tuple{Target, RenderGroup}).sig", "which(apply, Tuple{Target, OtherGroup}).sig", "which(apply, Tuple{Int, Int}).sig",
    "which(apply, Tuple{Int, RenderGroup}).sig == SIGNATURE", "which(apply, Tuple{Int, RenderGroup}).sig === SIGNATURE",
    "which(apply, Tuple{Int, RenderGroup}) === which(apply, Tuple{String, OtherGroup})", "which(apply, Tuple{Int, RenderGroup}) === which(apply, Tuple{Target, RenderGroup})",
    "which(nothing_here, Tuple{Vector{Int}}).sig", "which(nothing_here, Tuple{Vector{String}}).sig == Tuple{typeof(nothing_here), Vector}", "which(many, Tuple{Int, Int}).sig",
    "which(many, Tuple{Int, String}).sig", "which(preset, Tuple{Int}).sig", "which(preset, Tuple{Int, Int}).sig", "which(make, Tuple{Type{Target}}).sig",
    "which(make, Tuple{Type{Label}}).sig == Tuple{typeof(make), Type}", "which(twice, Tuple{Int, Int}).sig", "find_signature(1, RenderGroup())",
    "find_signature(Target(), RenderGroup())", "is_applied(1, RenderGroup())", "is_applied(Target(), RenderGroup())", "find_make(Target)",
    "find_make(Label) == Tuple{typeof(make), Type}", "find_make_of_value(Target)", "find_make_of_value(Label) != Tuple{typeof(make), Type}",
    "which(show, Tuple{IO, Label}).sig === Tuple{typeof(show), IO, Any}", "Tuple{typeof(make), Type{Target}}",
    "Tuple{typeof(make), Type{Target}} == which(make, Tuple{Type{Target}}).sig", "Tuple{typeof(make), Type{Target}} <: Tuple{typeof(make), Type}",
    "Tuple{typeof(make), Type} <: Tuple{typeof(make), Type{Target}}", "Tuple{typeof(make), Type{Target}} <: Tuple{typeof(make), DataType}",
    "Tuple{typeof(make), Type{Target}} <: Tuple{typeof(make), Any}", "Tuple{typeof(make), Type{Target}} <: Tuple{typeof(make), Type{Label}}",
    "Tuple{typeof(make), Type{RenderGroup}} <: Tuple{typeof(make), Type{<:Group}}", "Tuple{typeof(make), Type{Target}} <: Tuple{typeof(make), Type{<:Group}}",
    "Tuple{typeof(make), Type{<:Group}} <: Tuple{typeof(make), Type}", "typeof(Tuple{typeof(make), Type{Target}})", "which(make, Tuple{Type{Label}}).sig == (Tuple{typeof(make), Type{T}} where {T})",
    "which(make, Tuple{Type{Target}}).sig != Tuple{typeof(make), Type{T}} where {T}", "isabstracttype(hide(Tuple{typeof(make), Type{Target}}))", "isconcretetype(hide(Tuple{typeof(make), Type{Target}}))", "1 isa hide(Tuple{typeof(make), Type{Target}})"]

@testset "each question about the methods of a function has the answer of Julia" begin
    @test find_call_differences(METHOD_PROGRAM, ["string($call)" for call in METHOD_CALLS]; library = QUESTION_LIBRARY) == []
end

# Julia gives `false` for a type that only the run knows, and `true` for a constant in compiled code.
@testset "the question whether a tuple has the type of a signature ends the run" begin
    program = compile_program(QUESTION_LIBRARY * METHOD_PROGRAM * "function run(text::String)\n    return string((make, Target) isa hide(Tuple{typeof(make),Type{Target}}))\nend\n")
    @test contains(only(run_calls(program, ["run" => ""])).text, "the question whether a tuple is a Tuple{typeof(make)")
end

@testset "a question about methods that the language refuses" begin
    refusals = ["return applicable()" => [Compiler.APPLICABLE_FORM],
                "return applicable(draw, value; color = :red)" => ["`applicable` takes no keyword"],
                "return hasmethod(value, Tuple{<:Int})" => [Compiler.QUESTION_FORM],
                "return which(value, Tuple{Int}).sig" => [Compiler.WHICH_FORM],
                "return which(draw, Int).sig" => [Compiler.WHICH_FORM],
                "return which(draw, Tuple{<:Int}).sig" => [Compiler.WHICH_FORM]]
    for (body, messages) in refusals
        reading = Compiler.read_definitions("function run(value)\n$body\nend\n", Compiler.make_program().names)
        @test (body, [last(split(message, "`: "; limit = 2)) for message in reading.error_messages]) == (body, messages)
    end
end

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

# The language shows the type of a signature without a `where`: `Tuple{typeof(pick),Box}` for `Tuple{typeof(pick),Box{T}} where {T}`.
drop_parameter(text) = replace(text, " where T" => "", "{T}" => "", r"\bT\b" => "Any")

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

# These functions stay the same in each program, and the methods of `pick` change. So an edit changes only the blocks with the answers.
const ASKING_FUNCTIONS = """
    # group main.gl
    abstract type Item end
    struct Small <: Item
    end
    struct Large <: Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    function hide(value)::Any
        return value
    end
    function ask_values(f, value)
        return applicable(f, value)
    end
    function ask_two(value, other)
        return applicable(pick, value, other)
    end
    function ask_type(f, type)
        return hasmethod(f, Tuple{Type{type}})
    end
    function ask_name(f, name)
        return hasmethod(f, Tuple{Int}, (name,))
    end
    function find_signature(value)
        return which(pick, Tuple{typeof(value)}).sig
    end
    function is_general(value)
        return which(pick, Tuple{typeof(value)}).sig == Tuple{typeof(pick),Any}
    end
    """
const ASKED_METHODS = [
    """
    function pick(value)
        return 1
    end
    """,
    """
    function pick(value)
        return 1
    end
    function pick(value::Item)
        return 2
    end
    function pick(value::Int; color = 1)
        return 3
    end
    """,
    """
    function pick(value::Item)
        return 1
    end
    function pick(value::Box{Int}, other::Int)
        return 2
    end
    function pick(::Type{Small})
        return 3
    end
    """,
    """
    function pick(value::Int, others...; names...)
        return 1
    end
    function pick(value::Box)
        return 2
    end
    function pick(::Type{T}) where {T<:Item}
        return 3
    end
    """,
    """
    function pick(value::Small, other)
        return 1
    end
    function pick(value, other::Small)
        return 2
    end
    function pick(value::Large)
        return 3
    end
    """]
const ASKED_CALLS = [["ask_values(hide(pick), $value)" for value in ("1", "\"a\"", "Small()", "Large(1)", "Box(1)", "Box(\"a\")", "Small", "Large")];
                     ["ask_two($value, $other)" for value in ("1", "Small()", "Box(1)") for other in ("1", "Small()")];
                     ["ask_type(hide(pick), $type)" for type in ("Small", "Large", "Item", "Int")];
                     ["ask_name(hide(pick), $name)" for name in (":color", ":width")];
                     ["$ask($value)" for ask in ("find_signature", "is_general") for value in ("1", "\"a\"", "Small()", "Large(1)", "Box(1)")];
                     ["ask_values(hide(Large), 1)", "ask_values(hide(Large), \"a\")", "ask_values(hide(x -> x), 1)", "ask_values(hide(() -> 1), 1)", "applicable(hide(pick))"]]

# Each pair of two programs comes one time, the first directly before the second.
@testset "an edit of the methods of a function changes the answers about it" begin
    names = ["run_$index" for index in eachindex(ASKED_CALLS)]
    calls = make_text_functions(ASKED_CALLS)
    with_library_case("EditedQuestions") do send, _
        for version in [1, 2, 1, 3, 1, 4, 1, 5, 2, 3, 2, 4, 2, 5, 3, 4, 3, 5, 4, 5, 1]
            # The library stays, because the text is only the group `main.gl`.
            result = compare_case(send, ASKING_FUNCTIONS * ASKED_METHODS[version] * calls, names; options = ["main.gl", "--whole", "--all"])
            @test isempty(result.errors)
            @test [(version, ASKED_CALLS[parse(Int, chopprefix(name, "run_"))], expected, found) for (name, expected, found) in result.differences] == []
        end
    end
end

# The executable holds the block of each function that a question can ask about, and no other one.
@testset "an executable answers the questions about methods" begin
    names = ["run_$index" for index in eachindex(ASKED_CALLS)]
    start = "function print_all(arguments::Vector{String})\n" * join("    println($name(\"a\"))\n" for name in names) * "end\n"
    text = ASKING_FUNCTIONS * ASKED_METHODS[4] * make_text_functions(ASKED_CALLS) * start
    with_library_case("BuiltQuestions") do send, folder
        result = compare_case(send, text, names)
        @test isempty(result.errors)
        @test isempty(result.differences)
        path = joinpath(folder, "print_all")
        @test first(send("build", "main", "print_all(Vector{String})", path; limit = 120)) == 0
        program_module = define_in_julia(text)
        @test readlines(ignorestatus(`$path`)) == [run_in_julia(program_module, name, "a")[2] for name in names]
    end
end
