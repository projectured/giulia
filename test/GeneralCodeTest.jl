# General codes: a call with a value of an open type selects a method with type parameters when the program runs, and its code runs for each list of types. Each call is
# compared with stock Julia.

load_helpers("LanguageRun", "LanguageText")

const NOT_IN_RUN = CompilerInJulia.NOT_IN_RUN_YET

const GENERAL_PROGRAM = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Tag <: Item
        text::String
    end
    struct Box{T}
        value::T
    end
    struct Pair2{T,S}
        first::T
        second::S
    end
    function hide(value::Any)::Any
        return value
    end
    function name(value::T) where {T}
        return "one value"
    end
    function name(value::T) where {T<:Item}
        return "one item"
    end
    function name(values::Vector{T}) where {T}
        return "array"
    end
    function name(values::Vector{T}) where {T<:Item}
        return "array of items"
    end
    function name(value::Int)
        return "number"
    end
    function name(box::Box{T}) where {T}
        return "box"
    end
    function name(box::Box{Vector{T}}) where {T}
        return "box of an array"
    end
    function pair(a::T, b::T) where {T}
        return "same"
    end
    function pair(a, b)
        return "different"
    end
    function pair(a::Vector{T}, b::T) where {T}
        return "element"
    end
    function pair(a::Vector{T}, b::Vector{<:T}) where {T}
        return "below"
    end
    function pair(a::Pair2{T,S}, b::Union{Nothing,S}) where {T,S}
        return "second"
    end
    function read(box::Box{T}) where {T}
        return name(box.value)
    end
    function read_size(item::T) where {T<:Item}
        return name(item.size)
    end
    function first_of(box::Box{T}, other::T)::T where {T}
        return box.value
    end
    function walk(value::T, count::Int)::String where {T}
        if count == 0
            return name(value)
        end
        return walk(value, count - 1)
    end
    function keyword(value::T; size::Int = 2) where {T}
        if size > 2
            return name(value)
        end
        return "small"
    end
    function default(value::T, size::Int = 5) where {T}
        if size > 2
            return name(value)
        end
        return "small"
    end
    """
const GENERAL_VALUES = ["1", "\"x\"", "2.5", "nothing", "Label(1)", "Tag(\"a\")", "[1]", "[\"x\"]", "[Label(1)]", "Item[Label(1)]", "Any[1]", "Box{Int}(1)", "Box{Vector{Int}}([1])",
                        "Box{Any}(1)", "Box{Item}(Label(1))", "Pair2{Int,String}(1, \"a\")", "Pair2{Int,Any}(1, \"a\")", "Pair2{Int,Int}(1, 2)"]
const GENERAL_CALLS = [["$name(hide($value)$more)" for value in GENERAL_VALUES for (name, more) in (("name", ""), ("read", ""), ("read_size", ""), ("walk", ", 3"), ("keyword", ""),
                                                                                                  ("keyword", "; size = 3"), ("default", ""), ("default", ", 1"))];
                       ["pair(hide($value), hide($other))" for value in GENERAL_VALUES for other in GENERAL_VALUES]]

"The text of a program with a function for each call, which gives the text of the call or says that no method fits, and these functions."
function make_call_program(definitions, calls)
    functions = map(enumerate(calls)) do (index, call)
        "function run_$index(text::String)\n try\n  return $call\n catch exception\n  if exception isa MethodError\n   return \"no method\"\n  end\n  return \"another\"\n end\nend\n"
    end
    return definitions * join(functions), ["run_$index" => "a" for index in eachindex(calls)]
end

"The calls whose result is not that of stock Julia, with the text of Giulia."
function find_call_differences(definitions, calls)
    text, runs = make_call_program(definitions, calls)
    @test find_errors(ask_about(text)) == []
    return [calls[parse(Int, chopprefix(call, "run_"))] => result.text for ((call, _), _, result) in find_differences(text, runs)]
end

@testset "a call with values of open types selects a method with type parameters" begin
    differences = find_call_differences(GENERAL_PROGRAM, GENERAL_CALLS)
    # For some lists of types, stock Julia prefers one of two methods where none accepts fewer types. The compiler refuses the call with exact types, and the run finds no method.
    places = [(value, other) for value in GENERAL_VALUES for other in GENERAL_VALUES]
    exact = GENERAL_PROGRAM * join(["function exact_$index()\n return pair($value, $other)\nend\n" for (index, (value, other)) in enumerate(places)])
    refused = Dict(slot => message for (slot, _, message) in find_errors(ask_about(exact)))
    @test all(contains("none of them accepts fewer types"), values(refused))
    @test issubset(first.(differences), ["pair(hide($value), hide($other))" for (index, (value, other)) in enumerate(places) if haskey(refused, "exact_$index()")])
    @test unique(last.(differences)) == ["no method"]
end

# Methods with type parameters for the operations of the language, for the call of a struct value, and beside methods for one value.
const GENERAL_OPERATIONS = GENERAL_PROGRAM * """
    struct Shape{T}
        size::T
    end
    function (shape::Shape{T})(first::T, second::T) where {T}
        return "two of the type"
    end
    function (shape::Shape)(first, second)
        return "two others"
    end
    function call_shape(shape::Shape, first, second)
        return shape(first, second)
    end
    function Base.:(+)(box::Box{T}, other::T) where {T}
        return "box and value"
    end
    function Base.:(+)(box::Box{T}, other::Box{T}) where {T}
        return "two boxes"
    end
    function Base.:(==)(box::Box{T}, other::Box{T}) where {T}
        return true
    end
    function Base.:(<)(box::Box{T}, other::Box) where {T<:Item}
        return true
    end
    function Base.length(box::Box{T}) where {T}
        return 7
    end
    function Base.getindex(items::Vector{T}, label::Label) where {T<:Item}
        return "item at a label"
    end
    function Base.getindex(box::Box{T}, place::T) where {T}
        return "box at a value"
    end
    function add(value, other)
        result = value + other
        if result isa Int
            return "Int"
        elseif result isa Float64
            return "Float64"
        end
        return result
    end
    function compare(value, other)
        if value == other
            return "equal"
        end
        return "not equal"
    end
    function sort_two(value, other)
        if value < other
            return "less"
        end
        return "not less"
    end
    function measure(value)
        if length(value) == 7
            return "seven"
        end
        return "another length"
    end
    function get_at(value, place)
        result = value[place]
        if result isa String
            return result
        end
        return "a value"
    end
    """
const OPERATION_VALUES = ["1", "2.5", "\"x\"", "Label(1)", "[1]", "Item[Label(1)]", "Box{Int}(1)", "Box{Label}(Label(1))", "Box{Any}(1)"]
const GENERAL_OPERATION_CALLS = [["$name(hide($value), hide($other))" for value in OPERATION_VALUES for other in OPERATION_VALUES for name in ("add", "compare", "sort_two", "get_at")];
                                 ["measure(hide($value))" for value in OPERATION_VALUES];
                                 ["call_shape($shape, hide($value), hide($other))" for shape in ("Shape{Int}(1)", "Shape{Any}(1)", "Shape{Item}(Label(1))") for value in OPERATION_VALUES
                                                                                   for other in OPERATION_VALUES]]

@testset "an operation, and the call of a struct value, select a method with type parameters" begin
    # Julia has some operations that Giulia does not have, such as `[1] + [1]`. For two values of `Box{Any}`, it prefers one of two methods where none accepts fewer types.
    differences = filter(!startswith("Giulia has no ") ∘ last, find_call_differences(GENERAL_OPERATIONS, GENERAL_OPERATION_CALLS))
    @test differences == ["add(hide(Box{Any}(1)), hide(Box{Any}(1)))" => "no method"]
end

# In Julia, these methods would replace those of Base in the process of the test, so no comparison runs them there.
@testset "a method with type parameters in the place of a method of the language" begin
    text, runs = make_call_program("""
        function Base.:(<)(value::T) where {T}
            return "a test of one value"
        end
        function Base.:!(test::F) where {F<:Function}
            return "an opposite"
        end
        function hide(value::Any)::Any
            return value
        end
        function use(value)
            return <(value)
        end
        function use_function(test::Function)
            return !test
        end
        """, ["use(hide(1))", "use(hide(\"x\"))", "use_function(value -> true)"])
    @test find_errors(ask_about(text)) == []
    @test [result.text for result in run_calls(compile_program(text), runs)] == ["a test of one value", "a test of one value", "an opposite"]
end

# Each use of a type parameter that a general code does not have yet. The code runs until it comes to the use.
@testset "a use of a type parameter in a general code stops the run" begin
    program = """
        struct Box{T}
            value::T
        end
        function hide(value::Any)::Any
            return value
        end
        """
    bodies = ("other = T(value)", "test = T == Int", "text2 = string(T)", "action = other -> other isa T")
    definitions = [["function use(value::T, text)::String where {T}\n if text == \"no\"\n  return \"before\"\n end\n $body\n return \"after\"\nend\n" => "" for body in bodies];
                   "function use(value::T, text; other::Union{Nothing,T} = nothing) where {T}\n return text\nend\n" => " as the type of a keyword"]
    for (definition, place) in definitions
        text, runs = make_call_program(program * definition * "function use_text(value, text)\n result = use(value, text)\n if result isa String\n  return result\n end\n return \"another\"\nend\n",
                                       ["use_text(hide(1), \"no\")", "use_text(hide(1), \"yes\")"])
        @test (definition, find_errors(ask_about(text))) == (definition, [])
        before, after = run_calls(compile_program(text), runs)
        contains(place, "keyword") || @test (definition, before.text) == (definition, "before")
        @test (definition, after.outcome, after.text) == (definition, Giulia.stopped, "the type T$place in a call that selects its method in the run$NOT_IN_RUN")
    end
end

# In a general code, `values::Vector{T}` is an array whose element type only the run knows, and each element is a value of an open type.
const GENERAL_ARRAYS = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    mutable struct Cell
        value::Int
    end
    function hide(value::Any)::Any
        return value
    end
    function make_cells()
        return Vector{Cell}(undef, 2)
    end
    function name(value)
        return "a value"
    end
    function name(value::Int)
        return "Int"
    end
    function name(value::String)
        return "String"
    end
    function name(value::Item)
        return "Item"
    end
    function count_all(values::Vector{T}) where {T}
        count = 0
        for value in values
            count = count + 1
        end
        return string(count, " of ", length(values))
    end
    function name_all(values::Vector{T}) where {T}
        text = ""
        for value in values
            text = string(text, name(value), ";")
        end
        return text
    end
    function sum_sizes(values::Vector{T}) where {T<:Item}
        sum = 0
        for value in values
            sum = sum + value.size
        end
        return string(sum)
    end
    function sum_sizes(values)
        return "no items"
    end
    function grow(values::Vector{T}) where {T}
        passes = 0
        for value in values
            passes = passes + 1
            if passes < 3000
                push!(values, value)
            end
        end
        return string(passes, " ", length(values))
    end
    function skip(values::Vector{T}) where {T}
        text = ""
        for value in values
            if value isa Int
                continue
            elseif value isa Float64
                break
            end
            text = string(text, name(value))
        end
        return text
    end
    function pass_twice(values::Vector{T}) where {T}
        count = 0
        for value in values
            for other in values
                if value === other
                    count = count + 1
                end
            end
        end
        return string(count)
    end
    function keep_action(values::Vector{T}) where {T}
        actions = Function[]
        for value in values
            push!(actions, () -> name(value))
        end
        text = ""
        for action in actions
            text = string(text, action())
        end
        return text
    end
    function take_apart(values::Vector{T}) where {T}
        text = ""
        for (first, second) in values
            text = string(text, name(first), name(second))
        end
        return text
    end
    function change(values::Vector{T}) where {T}
        copied = copy(values)
        push!(copied, values[1])
        copied[1] = copied[length(copied)]
        last = pop!(copied)
        return string(length(values), length(copied), name(last), copied == values)
    end
    """
const ARRAY_VALUES = ["[1, 2]", "Int[]", "[\"x\", \"yz\"]", "[2.5f0]", "[1.0, -0.0, NaN]", "[true, false]", "['a', 'é']", "[:one, :two]", "[nothing]", "Any[1, \"x\", 2.5, nothing, :a, 'b']",
                      "UInt8[1, 255]", "Union{Nothing,Int}[1, nothing]", "[Label(1), Label(2)]", "Item[Label(3)]", "[[1], [2, 3]]", "[(1, \"a\"), (2, \"b\")]", "Any[(1, 2), Any[3, \"x\"]]", "make_cells()",
                      "Vector{String}(undef, 2)", "1", "\"text\""]
const ARRAY_CALLS = ["$name(hide($value))" for value in ARRAY_VALUES
                     for name in ("count_all", "name_all", "sum_sizes", "grow", "skip", "pass_twice", "keep_action", "take_apart", "change")]

@testset "an array and its elements in a general code" begin
    @test find_call_differences(GENERAL_ARRAYS, ARRAY_CALLS) == []
end

# A general code makes values of types that name its type parameters, and tests values for such types. The text of a value has the name of its type.
const MADE_TYPES = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Tag <: Item
        text::String
    end
    abstract type AbstractBox{T} end
    struct Box{T} <: AbstractBox{T}
        value::T
    end
    mutable struct Cell{T}
        value::T
        size::Int
    end
    struct Items{T<:Item}
        values::Vector{T}
        last::Union{Nothing,T}
    end
    struct Empty{T}
    end
    struct Nested{T,S}
        box::Box{T}
        cell::Cell{Vector{S}}
        parts::Tuple{T,S}
        other::Union{Nothing,AbstractBox{S}}
    end
    function hide(value::Any)::Any
        return value
    end
    function make_empty(value::T, other) where {T}
        return string(T[], Vector{T}[])
    end
    function make_array(value::T, other) where {T}
        items = T[value, value]
        push!(items, value)
        return string(items, [items, T[]])
    end
    function make_undefined(value::T, other) where {T}
        items = Vector{T}(undef, 2)
        items[1] = value
        items[2] = value
        return string(items, length(Vector{Box{T}}(undef, 3)))
    end
    function collect_two(value::T, other) where {T}
        return string(T[value, other])
    end
    function make_box(value::T, other) where {T}
        box = Box{T}(value)
        return string(box, Box{Vector{T}}(T[value]), Box{Union{Nothing,T}}(nothing), Box{Any}(box), Empty{T}())
    end
    function make_other_box(value::T, other) where {T}
        return string(Box{T}(other))
    end
    function make_cell(value::T, other::S) where {T,S}
        cell = Cell{Union{T,S}}(value, 3)
        text = string(cell)
        cell.value = other
        cell.size = 4
        return string(text, cell)
    end
    function make_nested(value::T, other::S) where {T,S}
        return string(Nested{T,S}(Box{T}(value), Cell{Vector{S}}(S[other], 1), (value, other), Box{S}(other)), Nested{S,T}(Box{S}(other), Cell{Vector{T}}(T[], 1), (other, value), nothing))
    end
    function make_items(value::T, other) where {T<:Item}
        return string(Items{T}(T[value], value), Items{T}(T[], nothing), Items{Item}(Item[value], nothing))
    end
    function make_items(value, other)
        return "no item"
    end
    function test_types(value::T, other) where {T}
        text = ""
        if other isa T
            text = "T "
        end
        if other isa Vector{T}
            text = string(text, "array ")
        end
        if other isa Box{T}
            text = string(text, "box ")
        end
        if other isa AbstractBox{T}
            text = string(text, "abstract box ")
        end
        if other isa Union{Nothing,T}
            text = string(text, "union ")
        end
        if other isa Tuple{T,T}
            text = string(text, "tuple ")
        end
        if value isa T && Box{T}(value) isa Box{T}
            text = string(text, "own")
        end
        return text
    end
    function test_exact(value::T, other) where {T}
        text = ""
        if 1 isa T
            text = "Int "
        end
        if "x" isa T
            text = string(text, "String ")
        end
        if (1, "x") isa Tuple{Int,T}
            text = string(text, "tuple")
        end
        return text
    end
    function claim(value::T, other) where {T}
        return string(other::T)
    end
    function claim_array(value::T, other) where {T}
        return string(length(other::Vector{T}))
    end
    function change(value::T, other)::T where {T}
        return other
    end
    function change_array(value::T, other)::Vector{T} where {T}
        if other isa Vector{T}
            return other
        end
        return T[other]
    end
    function change_union(value::T, other)::Union{Nothing,T} where {T}
        if other === 1
            return nothing
        end
        return other
    end
    function use_change(value, other)
        return string(change(value, other))
    end
    function use_change_array(value, other)
        return string(change_array(value, other))
    end
    function use_change_union(value, other)
        result = change_union(value, other)
        if result === nothing
            return "nothing"
        end
        return string(result)
    end
    function compare_types(value::T, other::S) where {T,S}
        text = ""
        if T === S
            text = "same "
        end
        if T === Int
            text = string(text, "Int ")
        end
        if S !== String
            text = string(text, "no String ")
        end
        if typeof(value) === T && Vector{T} !== Vector{S}
            text = string(text, "types")
        end
        return text
    end
    function make_again(value::T, count::Int)::String where {T}
        if count == 0
            return string(value)
        end
        return make_again(hide(Box{T}(value)), count - 1)
    end
    """
const MADE_VALUES = ["1", "2.5", "\"x\"", "nothing", "true", "'a'", ":name", "UInt8(7)", "Label(1)", "Tag(\"a\")", "[1]", "[2.5]", "Any[1, \"x\"]", "Item[Label(1)]", "[Label(2)]",
                     "Box{Int}(1)", "Box{Any}(1)", "Box{Union{Nothing,Int}}(1)", "Cell{Int}(1, 2)", "(1, 2)", "(1, \"x\")", "(first = 1, second = \"x\")", "Empty{Int}()"]
const MADE_FUNCTIONS = ("make_empty", "make_array", "make_undefined", "collect_two", "make_box", "make_other_box", "make_cell", "make_nested", "make_items", "test_types", "test_exact",
                        "claim", "claim_array", "use_change", "use_change_array", "use_change_union", "compare_types")
const MADE_CALLS = [["$name(hide($value), hide($other))" for value in MADE_VALUES for other in MADE_VALUES for name in MADE_FUNCTIONS];
                    ["make_again(hide($value), 5)" for value in MADE_VALUES]]

@testset "a general code makes and tests values of types that only the run knows" begin
    @test find_call_differences(MADE_TYPES, MADE_CALLS) == []
end
