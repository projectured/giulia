# Lists of the form `[first; second]` and `T[first; second]` in programs that also run in stock Julia, for `JoinedListTest`, `JoinedValueTest` and `JoinedPlaceTest`: the library, the types and the functions of these programs,
# and random lists. The parser makes the calls `vcat(first, second)` and `typed_vcat(T, first, second)` of the forms, and the library has the methods.

using Random: MersenneTwister
load_helpers("CallComparison", "Example", "InstanceUse", "LanguageRun", "LanguageText", "GeneratorUse")

const JOINED_LIBRARY = string(GENERATOR_LIBRARY, "\n", join(map(read_library_group, ["flags.gl", "substring.gl", "search.gl", "matrix.gl"]), "\n"), "\n")

const JOINED_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    struct Box{T}
        content::T
    end
    # A list of a program, which has no other method than those that each list needs.
    struct Steps <: AbstractVector{Int}
        count::Int
    end
    function size(steps::Steps)::Tuple{Int}
        return (steps.count,)
    end
    function Base.getindex(steps::Steps, place::Int)::Int
        return 10 * place
    end
    @noinline function hide(value)::Any
        return value
    end
    function describe(items)
        texts = [string(typeof(items), " ", length(items))]
        for item in items
            push!(texts, string(typeof(item), " ", item))
        end
        return join_texts(texts, ", ")
    end
    """

# The parts of the lists. Behind the lists stand values that are one item each, as a tuple and a text.
const JOINED_PARTS = ["[1, 2]", "[2.5]", "Int[]", "String[]", "Any[1, text]", "[text]", "[nothing]", "Union{Nothing,Int}[1, nothing]", "[Circle(1)]", "Shape[Square(2)]", "[:a => 1]", "1:3", "2:2:6", "Steps(2)",
                      "[true]", "falses(2)", "[[1], [2]]", "[Box(1)]", "UInt8[7]", "split(text, 'b')",
                      "3", "4.5", "UInt8(9)", "true", "'c'", "text", ":name", "nothing", "Circle(3)", "Square(4)", ":b => text", "(1, 2)", "Box(text)", "SubString(text, 1, 1)"]

const JOINED_GROUP_COUNT = parse(Int, get(ENV, "JOINED_GROUPS", "60"))

"Random groups of parts: many of two parts, and some of one part and of up to six."
draw_joined_groups(random) = [[rand(random, JOINED_PARTS) for _ in 1:count] for (count, times) in ((1, 10), (2, JOINED_GROUP_COUNT), (3, JOINED_GROUP_COUNT ÷ 3), (4, JOINED_GROUP_COUNT ÷ 4), (6, 10)) for _ in 1:times]

"The text of a program for stock Julia, where it gives its methods to the functions of `Base`."
write_for_julia(program) = replace(program, r"function size\(" => "function Base.size(")

"The groups whose list is another one in stock Julia, with the results of both. `make_text` gives the text of the list for the names of its parts and for the number of the group."
function find_joined_differences(groups; is_open, make_text)
    functions = map(enumerate(groups)) do (index, parts)
        names = ["part$place" for place in eachindex(parts)]
        lines = [is_open ? "    $name = hide($part)\n" : "    $name = $part\n" for (name, part) in zip(names, parts)]
        "function run_$index(text::String)\n$(join(lines))    return describe($(make_text(names, index)))\nend\n"
    end
    program = JOINED_PROGRAM * join(functions)
    asked = ask_about(JOINED_LIBRARY * program)
    @test find_errors(asked) == []
    free_program!(asked)
    compiled = compile_program(JOINED_LIBRARY * program)
    found = find_differences(compiled, write_for_julia(program), ["run_$index" => "ab" for index in eachindex(groups)]; time_limit = 60.0)
    differences = [(groups[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found]
    free_program!(compiled.questions)
    return differences
end

join_parts_of_text(names, index = 0) = "[" * join(names, "; ") * (length(names) == 1 ? ";]" : "]")
