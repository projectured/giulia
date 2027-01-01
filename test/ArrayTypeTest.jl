# The type of an array without a written type, such as `[a, b]`, whose values have different types. The compiler finds it for values whose types it knows, and the run process for the others.
# Each array is compared with the one of stock Julia: its type, the types of its elements, and which elements are the value itself and not a changed one.

using Random: MersenneTwister
load_helpers("CallComparison", "LanguageRun", "LanguageText")

const ARRAY_TYPE_LIBRARY = string(join(map(read_library_group, ["pair.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl", "missing.gl"]), "\n"), "\n")

const ARRAY_TYPE_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Shape end
    abstract type Round <: Shape end
    abstract type AbstractBox{T} end
    struct Circle <: Round
        size::Int
    end
    struct Oval <: Round
        size::Int
    end
    mutable struct Square <: Shape
        size::Int
    end
    struct Angle <: Real
        size::Int
    end
    struct Box{T} <: AbstractBox{T}
        content::T
    end
    struct Crate{T} <: AbstractBox{T}
        content::T
    end
    struct Shelf{A,B}
        first::A
        second::B
    end
    struct Tray{A,B} <: AbstractBox{B}
        first::A
        second::B
    end
    mutable struct Stack{T<:Real,A} <: AbstractBox{A}
        first::T
        second::A
    end
    function get_width(value)
        return value
    end
    function get_height(value)
        return value
    end
    @noinline function hide(value)::Any
        return value
    end
    function name_type(item)
        if item isa Tuple || item isa NamedTuple
            return "a tuple"
        end
        return string(typeof(item))
    end
    function describe(items, values)
        texts = [string(typeof(items))]
        for index in 1:length(values)
            push!(texts, string(name_type(items[index]), " ", items[index] === values[index]))
        end
        return join_texts(texts, ", ")
    end
    """

const ARRAY_VALUES = ["1", "2.5", "UInt8(3)", "Int32(4)", "1.5f0", "true", "text", "nothing", "missing", ":name", "'c'", "Circle(1)", "Oval(2)", "Square(3)", "Angle(1)", "Int", "Union{}", "[1]", "[2.5]", "[text]",
                      "Any[1]", "Union{Nothing,Int}[1, nothing]", "Union{Nothing,Float64}[1]", "Union{Missing,Int}[1, missing]", "Union{Missing,Nothing}[nothing]", "Union{Int,Float64}[1]", "Shape[Circle(1)]", "[Circle(1)]", "[nothing]", "[[1]]", "[[2.5]]", "Int[]",
                      "(1,)", "(2.5,)", "(1, 2)", "(text, 1)", "(1, 2.5, 3)", "()", "(nothing, 1)", "(missing, 1)", "((1,), 2)", "((2.5,), 2)", "(a = 1,)", "(b = text, c = 1)", "Box(1)", "Box(text)", "Crate(1)", "Crate(2.5)",
                      "Shelf(1, 2.5)", "Shelf(2.5, 1)", "Shelf(1, 1)", "Shelf(text, 1)", "Tray(1, text)", "Tray(1, 2.5)", "Tray(text, text)", "Stack(1, text)", "Stack(2.5, text)", "Stack(1, 1)", "get_width", "get_height", "1 => 2", "1 => 2.5", "text => 1", ":name => nothing", ":name => [1]", ":name => [2.5]", ":name => Circle(1)", ":name => Square(1)"]

# Values whose type the compiler knows in part. A call with their array selects a method by the type that the checker gives the array, so this type must be above that of the run.
const LIMITED_VALUES = ["Circle(1)" => "Shape", "Oval(1)" => "Union{Oval,Square}", "Square(1)" => "Union{Oval,Square}", "Square(1)" => "Union{Nothing,Shape}", "nothing" => "Union{Nothing,Shape}",
                        "1" => "Union{Nothing,Int}", "nothing" => "Union{Nothing,Int}", "1" => "Union{Missing,Int}", "missing" => "Union{Missing,Int}", "1" => "Real", "2.5" => "Real", "UInt8(1)" => "Union{UInt8,Float64}", "2.5" => "Union{UInt8,Float64}",
                        "Box(1)" => "Box", "Box(text)" => "Box", "Crate(1)" => "AbstractBox", "Box(Circle(1))" => "Box{<:Shape}", "Box(Square(1))" => "Box{<:Shape}", "[1]" => "Vector{<:Real}",
                        "[2.5]" => "Vector{<:Real}", "[Circle(1)]" => "Vector{<:Shape}", "[Square(1)]" => "Vector{<:Shape}", ":name => 1" => "Pair{Symbol}", ":name => text" => "Pair{Symbol}",
                        "text => 1" => "Pair", "(1, 2)" => "Tuple{Real,Int}", "(2.5, 1)" => "Tuple{Real,Int}", "(Circle(1), 1)" => "Tuple{Union{Circle,Nothing},Int}",
                        "(nothing, 1)" => "Tuple{Union{Circle,Nothing},Int}", "(1,)" => "Tuple{Vararg{Int}}", "(1, 2, 3)" => "Tuple{Vararg{Int}}", "text" => "AbstractString", "text" => "String", "3" => "Int"]

const CHOOSING_METHODS = join("function choose(items::$type)\n    return \"$type\"\nend\n" for type in
    ["Vector", "Vector{<:Shape}", "Vector{Shape}", "Vector{Oval}", "Vector{Union{Nothing,Shape}}", "Vector{<:Real}", "Vector{Int}", "Vector{Float64}", "Vector{Real}", "Vector{Union{Nothing,Int}}", "Vector{Union{Missing,Int}}", "Vector{Union{Missing,Nothing,Int}}",
     "Vector{Union{Nothing,Float64}}", "Vector{Any}", "Vector{Box}", "Vector{Box{Int}}", "Vector{<:Box}", "Vector{AbstractBox{Int}}", "Vector{<:AbstractBox}", "Vector{Vector}", "Vector{Vector{Float64}}",
     "Vector{Vector{Circle}}", "Vector{<:Vector}", "Vector{Pair{Symbol,Any}}", "Vector{Pair{Any,Int}}", "Vector{<:Pair}", "Vector{Pair{Symbol,Int}}", "Vector{Tuple{Real,Int}}", "Vector{Tuple{Any,Int}}",
     "Vector{Tuple{Int,Int}}", "Vector{<:Tuple}", "Vector{Tuple{Int,Vararg{Int}}}", "Vector{String}", "Vector{<:AbstractString}"])

"The text of a function that makes an array of some values and describes it. With `is_open`, the compiler does not know their types."
function make_array_function(name, values; is_open)
    names = ["v$index" for index in eachindex(values)]
    lines = [is_open ? "    $variable = hide($value)\n" : "    $variable = $value\n" for (variable, value) in zip(names, values)]
    return "function $name(text::String)\n$(join(lines))    return describe([$(join(names, ", "))], Any[$(join(names, ", "))])\nend\n"
end

"The text of a type of stock Julia with the limits that the language writes: `Stack{<:Real, String}` for `Stack{T, String} where T<:Real`."
function write_limits(text)
    found = match(r" where (\w+)(<:\w+)?", text)
    found === nothing && return text
    before = replace(text[1:found.offset-1], Regex("\\b$(found[1])\\b") => something(found[2], "<:Any"))
    return write_limits(before * text[found.offset+ncodeunits(found.match):end])
end

"""
The groups of values whose array has not the type and the elements of stock Julia, with the results of both, and the type of stock Julia for each group that the compiler refuses.
`starts` is that of `compile_program`.
"""
function find_array_differences(groups; is_open, starts = nothing)
    functions = ["run_$index" => make_array_function("run_$index", values; is_open) for (index, values) in enumerate(groups)]
    errors = find_errors(ask_about(ARRAY_TYPE_LIBRARY * ARRAY_TYPE_PROGRAM * join(last.(functions))))
    @test all(error -> startswith(error[3], "write `Any[...]` for an array with values of the types "), errors)
    refused = Set(chopsuffix(error[1], "(String)") for error in errors)
    kept = [(name, text) for (name, text) in functions if name ∉ refused]
    found = find_differences(ARRAY_TYPE_PROGRAM * join(last.(kept)), [name => "ab" for (name, _) in kept]; known_text = ARRAY_TYPE_LIBRARY, time_limit = 60.0, starts)
    different = [(groups[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found if write_limits(expected[2]) != result.text]
    refusing = define_in_julia(ARRAY_TYPE_PROGRAM * join(text for (name, text) in functions if name ∈ refused))
    return different, [run_in_julia(refusing, name, "ab")[2] for name in refused]
end

# The number of the groups of each kind. `ARRAY_GROUPS=2000 julia --project test/runtests.jl ArrayTypeTest` compares more of them.
const ARRAY_GROUP_COUNT = parse(Int, get(ENV, "ARRAY_GROUPS", "150"))

"Random groups of two and of three values. A `Bool` beside an `Angle` calls the constructor of the struct in Julia, and this is no part of the comparison."
function draw_array_groups(random, values)
    groups = [[rand(random, values) for _ in 1:count] for count in (2, 3) for _ in 1:ARRAY_GROUP_COUNT]
    return filter(group -> !("true" in group && "Angle(1)" in group), groups)
end

@testset "an array of values with known types has the type of stock Julia" begin
    different, refused = find_array_differences(draw_array_groups(MersenneTwister(1), ARRAY_VALUES); is_open = false)
    @test different == []
    # Julia has a type for tuples with the same names or with the same types, and the language does not.
    @test all(contains(r"^Vector\{(Union\{Nothing, )?NamedTuple\{(names|\(:)"), refused)
end

@testset "an array of values whose types only the run knows has the type of stock Julia" begin
    # The run process makes no tuple type with names that no code names.
    different, refused = find_array_differences(draw_array_groups(MersenneTwister(2), filter(!contains(" = "), ARRAY_VALUES)); is_open = true)
    @test different == []
    @test refused == []
end

@testset "two structs with the same name and one equal part have the type of stock Julia in a program without the block of this name" begin
    # No code of the program calls a type that only the run knows, so the run process finds the types above the structs in those of the two values.
    values = filter(contains(r"^(Shelf|Tray|Stack)\("), ARRAY_VALUES)
    groups = [[[first, second] for first in values for second in values]; [rand(random, values, 3) for random in (MersenneTwister(5),) for _ in 1:ARRAY_GROUP_COUNT]]
    @test find_array_differences(groups; is_open = true, starts = RUN_FUNCTIONS) == ([], [])
end

@testset "the checker gives an array a type above that of the run" begin
    groups = [[first, second] for first in LIMITED_VALUES for second in LIMITED_VALUES]
    append!(groups, [[value] for value in LIMITED_VALUES], [[rand(random, LIMITED_VALUES) for _ in 1:3] for random in (MersenneTwister(3),) for _ in 1:ARRAY_GROUP_COUNT])
    functions = map(enumerate(groups)) do (index, group)
        values = join(["hide($value)::$type" for (value, type) in group], ", ")
        "function run_$index(text::String)\n    items = [$values]\n    return string(typeof(items), \" \", choose(items), \" \", length(items))\nend\n"
    end
    program = ARRAY_TYPE_PROGRAM * CHOOSING_METHODS * join(functions)
    @test find_errors(ask_about(ARRAY_TYPE_LIBRARY * program)) == []
    found = find_differences(program, ["run_$index" => "ab" for index in eachindex(groups)]; known_text = ARRAY_TYPE_LIBRARY, time_limit = 60.0)
    @test [(groups[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found] == []
end

@testset "an array with the parts of a list has the type of stock Julia" begin
    values = ["1", "2.5", "UInt8(3)", "text", "nothing", ":name", "Circle(1)", "Oval(2)", "Square(3)", "Box(1)", "Box(text)", "Crate(1)", "(1,)", "(2.5, 1)"]
    random = MersenneTwister(4)
    functions = map(1:ARRAY_GROUP_COUNT) do index
        first, second, third = rand(random, values), rand(random, values), rand(random, values)
        list = rand(random, ["($second, $third)", "Any[$second, $third]", "Any[]", "[$second]", "()"])
        array = rand(random, ["[$first, $list...]", "[$list..., $first]", "[$list..., $list...]"])
        "function run_$index(text::String)\n    return string(typeof($array))\nend\n"
    end
    program = ARRAY_TYPE_PROGRAM * join(functions)
    @test find_errors(ask_about(ARRAY_TYPE_LIBRARY * program)) == []
    found = find_differences(program, ["run_$index" => "ab" for index in eachindex(functions)]; known_text = ARRAY_TYPE_LIBRARY, time_limit = 60.0)
    @test [(functions[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found] == []
end

@testset "the messages of an array whose type is not in the language" begin
    find_messages(statement) = last.(find_errors(ask_about("function use(x)\n    $statement\nend\n")))
    @test find_messages("return [Val(:a), Val(:b)]") ==
          ["write `Val[...]` for an array with a `Val`; Julia gives an array without a written type the type of the value, such as `Vector{Val{:dark}}`"]
    text, runs = make_call_program("abstract type Holder{T} end\nstruct Shelf{A,B} <: Holder{Vector{A}}\n    first::A\n    second::B\nend\nfunction hide(x)::Any\n    return x\nend\n", ["string(length([hide(Shelf(1, 2)), hide(Shelf(1.5, 2))]))"])
    stopped = only(run_calls(compile_program(text; starts = RUN_FUNCTIONS), runs))
    @test (stopped.outcome, stopped.text) ==
          (Giulia.stopped, "an array without a written type, such as `Any[...]`, for values of the types Shelf{Int64, Int64} and Shelf{Float64, Int64} is not in the language yet")
end

@testset "a list from a rule with pairs of two types has a type with an open last part, which a method can take" begin
    program = """
        make_pairs(values::Vector{Any}) = [:a => value for value in values]
        pick(items::Vector{Pair{Symbol}}) = "open pairs"
        pick(items::Vector{Pair{Symbol,Int}}) = "pairs with an Int"
        pick(items::Any) = "other"
        find_first(items::Vector{<:Pair{A}}) where {A} = string(A)
        find_second(items::Vector{Pair{A,B}}) where {A,B} = string(B)
        find_second(items::Vector) = "no exact type"
        function run_pairs(text::String)
            items = make_pairs(Any[1, text])
            push!(items, :c => 2.5)
            return string(typeof(items), typeof(items) === Vector{Pair{Symbol}}, items isa Vector{Pair{Symbol}}, items isa Vector{Pair{Symbol,Any}}, items isa Vector{<:Pair}, pick(items), pick(make_pairs(Any[1, 2])), find_first(items),
                          find_second(items), find_second(make_pairs(Any[1, 2])), items[2].second, typeof(copy(items)), items)
        end
        """
    for is_direct in (false, true)
        compiled = compile_program(ARRAY_TYPE_LIBRARY * program; is_direct, starts = RUN_FUNCTIONS)
        @test find_differences(compiled, program, ["run_pairs" => "b"]) == []
        free_program!(compiled.questions)
    end
end
