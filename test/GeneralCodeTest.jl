# General codes: a call with a value of an open type selects a method with type parameters when the program runs, and its code runs for each list of types. Each call is
# compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "NewServerUse")

using Random: Xoshiro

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

@testset "a call with values of open types selects a method with type parameters" begin
    differences = find_call_differences(GENERAL_PROGRAM, GENERAL_CALLS)
    # For some lists of types, stock Julia prefers one of two methods where none accepts fewer types. The compiler refuses the call with exact types, and the run stops there.
    places = [(value, other) for value in GENERAL_VALUES for other in GENERAL_VALUES]
    exact = GENERAL_PROGRAM * join(["function exact_$index()\n return pair($value, $other)\nend\n" for (index, (value, other)) in enumerate(places)])
    refused = Dict(slot => message for (slot, _, message) in find_errors(ask_about(exact)))
    @test all(contains("none of them accepts fewer types"), values(refused))
    @test issubset(first.(differences), ["pair(hide($value), hide($other))" for (index, (value, other)) in enumerate(places) if haskey(refused, "exact_$index()")])
    @test !isempty(differences) && all(endswith("none of them accepts fewer types; Julia can prefer one of them, and the language does not know which one"), last.(differences))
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
    # Julia has some operations that Giulia does not have, such as `[1] + [1]`. For two values of `Box{Any}`, it prefers one of two methods where none accepts fewer types,
    # so the run stops.
    differences = filter(!startswith("Giulia has no ") ∘ last, find_call_differences(GENERAL_OPERATIONS, GENERAL_OPERATION_CALLS))
    @test first.(differences) == ["add(hide(Box{Any}(1)), hide(Box{Any}(1)))"]
    @test endswith(last(only(differences)), "none of them accepts fewer types; Julia can prefer one of them, and the language does not know which one")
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
    bodies = ("other = T(value)", "text2 = string(T)", "action = (other::T) -> 1", "other = invoke(hide, Tuple{T}, value)")
    for body in bodies
        definition = "function use(value::T, text)::String where {T}\n if text == \"no\"\n  return \"before\"\n end\n $body\n return \"after\"\nend\n"
        text, runs = make_call_program(program * definition * "function use_text(value, text)\n result = use(value, text)\n if result isa String\n  return result\n end\n return \"another\"\nend\n",
                                       ["use_text(hide(1), \"no\")", "use_text(hide(1), \"yes\")"])
        @test (definition, find_errors(ask_about(text))) == (definition, [])
        before, after = run_calls(compile_program(text), runs)
        @test (definition, before.text) == (definition, "before")
        @test (definition, after.outcome, after.text) == (definition, Giulia.stopped, "the type T in a call that selects its method in the run$NOT_IN_RUN")
    end
    # A default value of a keyword that does not have the declared type ends the run as in stock Julia, after each other default value is computed.
    text, runs = make_call_program(program * "function keep(value::T; other::T = hide(1))::String where {T}\n return \"kept\"\nend\n", ["keep(hide(1))", "keep(hide(\"x\"))"])
    @test [call.text for call in run_calls(compile_program(text), runs)] == ["kept", "no method"]
    # A struct that can not change has no empty field that holds an address, and only the run knows whether the field `value` holds one.
    row = "struct Row{T}\n size::Int\n value::T\n function Row{T}(size::Int) where {T}\n  return new{T}(size)\n end\nend\n"
    make_row = "function make_row(value::T) where {T}\n row = Row{T}(5)\n return string(row.size)\nend\n"
    text, runs = make_call_program(program * row * make_row, ["make_row(1)", "make_row(hide(1))"])
    exact, general = run_calls(compile_program(text), runs)
    @test (exact.text, general.outcome) == ("5", Giulia.stopped)
    @test general.text == "a `new` that leaves a field of Row{T} without a value, in a code whose types only the run knows,$NOT_IN_RUN"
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
            text = string(text, action()::String)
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
                     for name in ("count_all", "name_all", "sum_sizes", "grow", "skip", "pass_twice", "keep_action", "change")]

@testset "an array and its elements in a general code" begin
    @test find_call_differences(GENERAL_ARRAYS, ARRAY_CALLS) == []
end

# A value of an open type gives its elements one after the other, in a loop and in `first, second = value`. The same body stands in a function without a type parameter and in a general code.
const WALK_BODIES = [
    "take_two" => "first, second = value\n return string(name(first), name(second))",
    "take_four" => "first, _, third, fourth = value\n return string(name(first), name(third), name(fourth))",
    "take_places" => "places = Any[0, 0]\n places[2], places[1] = value\n return string(name(places[1]), name(places[2]))",
    "take_none" => "taken = \"\"\n try\n taken = \"start\"\n first, second, third = value\n taken = name(third)\n catch exception\n taken = string(taken, exception isa BoundsError)\n end\n return taken",
    "walk" => "text = \"\"\n for part in value\n text = string(text, name(part))\n end\n return text",
    "walk_pairs" => "text = \"\"\n for (first, second) in value\n text = string(text, name(second), name(first))\n end\n return text",
    "walk_twice" => "count = 0\n for part in value\n for other in value\n count = count + 1\n end\n if count > 5\n break\n end\n end\n return string(count)",
    "walk_growing" => "count = 0\n for part in value\n count = count + 1\n if count < 4 && value isa Vector\n push!(value, part)\n continue\n end\n end\n return string(count)",
    "walk_shrinking" => "count = 0\n for part in value\n count = count + 1\n if value isa Vector\n pop!(value)\n end\n end\n return string(count)",
    "keep_parts" => "actions = Function[]\n for part in value\n push!(actions, () -> name(part))\n end\n text = \"\"\n for action in actions\n text = string(text, action()::String)\n end\n return text",
    "take_in_closure" => "taken = ((first, second), other) -> string(name(second), name(first), name(other))\n return taken(value, 1)::String"]
const WALK_VALUES = ["1", "2.5", "true", "'c'", "UInt8(1)", "\"\"", "\"xy\"", "\"añ€𝔸b\"", "make_broken_text()", "()", "(1, 2)", "(1, \"x\", nothing)", "(a = 1, b = \"x\", c = 'c')", "[1, 2, 3]",
                     "Int[]", "Any[1, \"x\", nothing, 2.5]", "[[1, 2], [3, 4]]", "[(1, 2), (3, 4)]", "Any[(1, \"x\"), [1, 2], \"yz\", (a = 1, b = 2)]", "[\"ab\", \"cd\"]", "Item[Label(1), Label(2)]",
                     "Vector{String}(undef, 2)", "[make_cells()]", "nothing", "Label(1)", ":ab", "name"]
const WALKS = GENERAL_ARRAYS * "function make_broken_text()\n return String(copy(UInt8[195, 40, 224, 128, 128, 128, 255, 195]))\nend\n" *
              join("function $name(value$type)::String$parameters\n $body\nend\n" for (name, body) in WALK_BODIES for (name, type, parameters) in ((name, "", ""), ("general_$name", "::T", " where {T}")))

@testset "a value of an open type gives its elements one after the other" begin
    calls = ["$start$name(hide($value))" for (name, _) in WALK_BODIES for start in ("", "general_") for value in WALK_VALUES]
    differences = withenv(() -> find_call_differences(WALKS, calls), "GIULIA_SEARCH_EACH" => "1")
    # Julia throws a `MethodError` of `iterate` for a value without elements, and this function is not in the language yet. A `Label` in an array has no parts either.
    @test all(contains(r"^a walk over the elements of a value of the type .* is not in the language yet$"), last.(differences))
    @test Set(match(r"\(hide\((.*)\)\)$", first(difference))[1] for difference in differences) == Set(["nothing", "Label(1)", ":ab", "name", "Item[Label(1), Label(2)]"])
end

# The type of the elements is that of the values: here each value gives an `Int`, or nothing at all.
@testset "a walk over a value of a union with one type of elements" begin
    text = """
        function add(values::Union{Nothing,Vector{Int},Tuple{Int,Int}})::Int
            total = 0
            for value in values
                total = total + value
            end
            first, second = values
            return total + 10 * first + second
        end
        function run(argument::String)
            return string(add([1, 2, 3]), add((4, 5)))
        end
        """
    @test find_differences(text, ["run" => "a"]) == []
    @test find_errors(ask_about("abstract type Item end\nfunction walk(item::Item)\n for part in item\n end\n return 1\nend")) ==
          [("walk(Item)", 2, "there is no method iterate(Item); `for` calls it for the first element, so write `Base.iterate`")]
end

# The array `[(value, 1)]` in a general code has the type of the tuple that the run makes.
const TUPLE_ARRAYS = """
    function hide(value::Any)::Any
        return value
    end
    function name(values::Vector{Tuple{Int,Int}})
        return "pairs of Ints"
    end
    function name(values::Vector{Tuple{T,Int}}) where {T}
        return "pairs with an Int"
    end
    function name(values::Vector{T}) where {T}
        return "values"
    end
    function make_pairs(value::T) where {T}
        return name([(value, 1)])
    end
    function make_inner(value::T) where {T}
        return name([((value, 1), 2), ((value, 3), 4)])
    end
    function make_named(value::T) where {T}
        values = [(first = value, second = (value, 1))]
        return string(hide(values) isa Vector{@NamedTuple{first::Int, second::Tuple{Int,Int}}}, hide(values) isa Vector{@NamedTuple{first::T, second::Tuple{T,Int}}}, values[1].second[2])
    end
    function walk_pairs(value::T) where {T}
        text = ""
        for (part, count) in [(value, 1), (value, 2)]
            text = string(text, count, part isa T)
        end
        return text
    end
    """

@testset "an array of tuples whose types only the run knows" begin
    values = ["1", "2.5", "\"x\"", "nothing", ":a", "[1]", "Any[1]", "name"]
    calls = ["$name(hide($value))" for name in ("make_pairs", "make_inner", "make_named", "walk_pairs") for value in values]
    @test withenv(() -> find_call_differences(TUPLE_ARRAYS, calls), "GIULIA_SEARCH_EACH" => "1") == []
end

# The last part of a tuple type can repeat, in the type of an argument and in a type that the run makes.
const REPEATED_PARTS = """
    function hide(value::Any)::Any
        return value
    end
    struct Box{T}
        value::T
    end
    function count_others(values::Vector{Tuple{Int,Vararg{T}}}) where {T}
        return "an Int and others"
    end
    function count_others(values::Vector{Tuple{String,Vararg{T}}}) where {T}
        return "a text and others"
    end
    function count_others(values)
        return "another value"
    end
    function name_equal(values::Vector{<:Tuple{T,Vararg{T}}}) where {T}
        return "parts of one type"
    end
    function name_equal(values::Vector{<:Tuple})
        return "tuples"
    end
    function name_equal(values)
        return "another value"
    end
    function name_box(box::Box{Tuple{T,Vararg{S}}}) where {T,S}
        return "a part and others"
    end
    function name_box(box::Box{T}) where {T}
        return "a box"
    end
    function make_steps(value::T) where {T}
        steps = Tuple{Vararg{T}}[(), (value,), (value, value)]
        return string(length(steps), hide(steps) isa Vector{Tuple{Vararg{Int}}}, hide(steps) isa Vector{Tuple{Vararg{T}}}, hide(steps) isa Vector{<:Tuple}, length(steps[3]))
    end
    function test_parts(value::T, other) where {T}
        return string(other isa Tuple{Vararg{T}}, other isa Tuple{T,Vararg{Int}}, other isa Union{Nothing,Tuple{Int,Vararg{T}}}, other isa Tuple{Vararg{Vector{T}}})
    end
    function make_held(value::T) where {T}
        box = Box{Tuple{Int,Vararg{T}}}((1, value, value))
        return string(name_box(box), length(box.value), box.value[3] isa T)
    end
    """
const REPEATED_VALUES = ["Tuple{Int,Vararg{Int}}[]", "Tuple{Int,Vararg{String}}[(1, \"a\")]", "Tuple{String,Vararg}[]", "Tuple{Vararg{Int}}[()]", "Tuple{Int,Int}[]", "Tuple{Int,String}[]",
                         "Tuple{Int}[]", "Tuple{}[]", "Tuple[]", "[1]", "Tuple{Int,Int,Int,Vararg{Int}}[]", "Tuple{Any,Vararg{Int}}[]"]
const REPEATED_CALLS = [["$name(hide($value))" for name in ("count_others", "name_equal") for value in REPEATED_VALUES];
                        ["name_box(hide(Box{$type}($value)))" for (type, value) in ("Tuple{Int,Vararg{String}}" => "(1, \"a\")", "Tuple{Vararg{Int}}" => "()", "Tuple{Int,Int}" => "(1, 2)", "Tuple" => "()")];
                        ["$name(hide($value))" for name in ("make_steps", "make_held") for value in ("1", "2.5", "\"x\"", "nothing", "[1]")];
                        ["test_parts(hide($value), hide($other))" for value in ("1", "\"x\"")
                         for other in ("()", "(1,)", "(1, 2)", "(\"x\", 1)", "(1, \"x\", \"y\")", "([1], [2])", "([\"x\"],)", "nothing", "(a = 1,)")]]

@testset "a tuple type with a part that repeats in a general code" begin
    @test find_call_differences(REPEATED_PARTS, REPEATED_CALLS) == []
end

# A general code makes values of types that name its type parameters, and tests values for such types. The text of a value has the name of its type.
const NAMED_TYPES = ["Int", "Float64", "String", "Nothing", "Bool", "Char", "Symbol", "UInt8", "Float32", "Int8", "Label", "Tag", "Vector{Int}", "Vector{Float64}", "Vector{Any}", "Vector{Item}",
                     "Vector{Label}", "Box{Int}", "Box{Any}", "Box{Union{Nothing,Int}}", "Cell{Int}", "Tuple{Int,Int}", "Tuple{Int,String}", "@NamedTuple{first::Int,second::String}", "Empty{Int}"]

"A function that names the type of a value by a comparison with each type of a list. It has no type parameter, so its code is exact."
const NAME_TYPE = let types = unique([NAMED_TYPES; ["$name{$type}" for type in NAMED_TYPES for name in ("Vector", "Box", "Cell", "Empty", "Vector{Vector", "Box{Vector")]])
    types = [type * "}"^(count('{', type) - count('}', type)) for type in types]
    append!(types, ["Items{Label}", "Items{Tag}", "Items{Item}", "Nested{Int,String}", "Nested{Label,Vector{Int}}", "Cell{Union{Int,String}}"])
    string("function name_type(value::Any)::String\n", ("    if typeof(value) === $type\n        return \"$type\"\n    end\n" for type in types)..., "    return \"another type\"\nend\n")
end

"A method for each type that `string` takes."
const SHOW_PLAIN = join("function show_content(value::$type)::String\n    return string(value)\nend\n" for type in NAMED_TYPES[1:10])

const SHOWN_TYPES = NAME_TYPE * SHOW_PLAIN * """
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
        other::Union{Nothing,AbstractBox{S}}
    end
    function hide(value::Any)::Any
        return value
    end
    function show_value(value::Any)::String
        if value isa Tuple{Any,Any}
            return "a tuple; "
        elseif value isa NamedTuple
            return "a tuple with names; "
        end
        return string(name_type(value), " ", show_content(value), "; ")
    end
    function show_content(label::Label)::String
        return string(label.size)
    end
    function show_content(tag::Tag)::String
        return tag.text
    end
    function show_content(values::Vector)::String
        text = ""
        for value in values
            text = string(text, show_value(value))
        end
        return string("[", text, "]")
    end
    function show_content(box::Box)::String
        return string("(", show_value(box.value), ")")
    end
    function show_content(cell::Cell)::String
        return string("(", show_value(cell.value), cell.size, ")")
    end
    function show_content(items::Items)::String
        return string("(", show_value(items.values), show_value(items.last), ")")
    end
    function show_content(nested::Nested)::String
        return string("(", show_value(nested.box), show_value(nested.cell), show_value(nested.other), ")")
    end
    function show_content(value::Any)::String
        return ""
    end
    """

const MADE_TYPES = SHOWN_TYPES * """
    function make_empty(value::T, other) where {T}
        return string(show_value(T[]), show_value(Vector{T}[]))
    end
    function make_array(value::T, other) where {T}
        items = T[value, value]
        push!(items, value)
        return string(show_value(items), show_value([items, T[]]))
    end
    function make_undefined(value::T, other) where {T}
        items = Vector{T}(undef, 2)
        items[1] = value
        items[2] = value
        return string(show_value(items), length(Vector{Box{T}}(undef, 3)))
    end
    function collect_two(value::T, other) where {T}
        return show_value(T[value, other])
    end
    function collect_own(value::T, other::S) where {T,S}
        values = [value, other]
        push!(values, other)
        return string(show_value([value]), show_value(values), show_value([[value], [value, value]]))
    end
    function make_box(value::T, other) where {T}
        box = Box{T}(value)
        return string(show_value(box), show_value(Box{Vector{T}}(T[value])), show_value(Box{Union{Nothing,T}}(nothing)), show_value(Box{Any}(box)), show_value(Empty{T}()))
    end
    function make_other_box(value::T, other) where {T}
        return show_value(Box{T}(other))
    end
    function make_cell(value::T, other::S) where {T,S}
        cell = Cell{Union{T,S}}(value, 3)
        text = show_value(cell)
        cell.value = other
        cell.size = 4
        return string(text, show_value(cell))
    end
    function make_nested(value::T, other::S) where {T,S}
        return string(show_value(Nested{T,S}(Box{T}(value), Cell{Vector{S}}(S[other], 1), Box{S}(other))), show_value(Nested{S,T}(Box{S}(other), Cell{Vector{T}}(T[], 1), nothing)))
    end
    function make_items(value::T, other) where {T<:Item}
        return string(show_value(Items{T}(T[value], value)), show_value(Items{T}(T[], nothing)), show_value(Items{Item}(Item[value], nothing)))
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
        return show_value(other::T)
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
        return show_value(change(value, other))
    end
    function use_change_array(value, other)
        return show_value(change_array(value, other))
    end
    function use_change_union(value, other)
        return show_value(change_union(value, other))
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
            return show_value(value)
        end
        return make_again(hide(Box{T}(value)), count - 1)
    end
    """
const MADE_VALUES = ["1", "2.5", "\"x\"", "nothing", "true", "'a'", ":name", "UInt8(7)", "Label(1)", "Tag(\"a\")", "[1]", "[2.5]", "Any[1, \"x\"]", "Item[Label(1)]", "[Label(2)]",
                     "Box{Int}(1)", "Box{Any}(1)", "Box{Union{Nothing,Int}}(1)", "Cell{Int}(1, 2)", "[(1, 2)]", "[(1, \"x\")]", "[(first = 1, second = \"x\")]", "Empty{Int}()"]
const MADE_FUNCTIONS = ("make_empty", "make_array", "make_undefined", "collect_two", "make_box", "make_other_box", "make_cell", "make_nested", "make_items", "test_types", "test_exact",
                        "claim", "claim_array", "use_change", "use_change_array", "use_change_union", "compare_types")
# Each function gets each value two times, and some random pairs.
const MADE_PAIRS = [(value, other) for value in MADE_VALUES for other in MADE_VALUES]
const MADE_CALLS = [["$name(hide($value), hide($other))" for (index, name) in enumerate(MADE_FUNCTIONS)
                     for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); shuffle(Xoshiro(index), MADE_PAIRS)[1:60]]];
                    ["make_again(hide($value), 5)" for value in MADE_VALUES]]

# `[a, b]` takes values of one type, or numbers, which Julia changes to one type.
const COLLECTED_NUMBERS = ["1", "2.5", "1.5f0", "true", "UInt8(7)", "Int8(-3)"]
const COLLECTED_CALLS = [["collect_own(hide($value), hide($value))" for value in [MADE_VALUES; "(1, 2)"]];
                         ["collect_own(hide($value), hide($other))" for value in COLLECTED_NUMBERS for other in COLLECTED_NUMBERS]]

@testset "a general code makes and tests values of types that only the run knows" begin
    # The run changes no array into one of another type, and a stop says it.
    differences = find_call_differences(MADE_TYPES, [MADE_CALLS; COLLECTED_CALLS])
    @test filter(((_, text),) -> !contains(text, "Giulia does not change a value of"), differences) == []
    @test length(differences) < 150
    text, runs = make_call_program(MADE_TYPES, ["collect_own(hide(1), hide(\"x\"))", "collect_own(hide((1, 2)), hide((1, \"x\")))", "make_empty(hide((1, 2)), 1)"])
    different, tuples, type = run_calls(compile_program(text), runs)
    @test (different.outcome, different.text) == (Giulia.stopped, "an array of values with different types, whose types only the run knows, is not in the language yet")
    @test (tuples.outcome, tuples.text) == (different.outcome, different.text)
    # The selection finds no type for the parts of a tuple.
    @test (type.outcome, type.text) == (Giulia.stopped, "a type parameter as a type, when its value is a tuple in the place of an open type, is not in the language yet")
end

# The other ways to a method with type parameters: keywords, default values, constructors, closures, the call of a struct value, a function as a value and `hasmethod`. Some of the
# functions use a type parameter as a value.
const OTHER_WAYS = SHOWN_TYPES * """
    struct Held{T}
        value::T
        size::Int
        function Held{T}(value::T) where {T}
            return new{T}(value, 1)
        end
        function Held{T}(values::Vector{T}, size::Int) where {T}
            return new{T}(values[1], size)
        end
    end
    function show_content(held::Held)::String
        return string("(", show_value(held.value), held.size, ")")
    end
    function keep(value::T; other::T = value, count::Int = 2) where {T}
        return string(show_value(other), count)
    end
    function keep_result(value::T; other = value)::T where {T}
        return other
    end
    function keep_array(value::T; others::Vector{T} = T[]) where {T}
        push!(others, value)
        return show_value(others)
    end
    function keep_type(value::T; type = T) where {T}
        return string(type === T)
    end
    # Each default value fits only for some types.
    function keep_count(value::T; count::Int = value) where {T}
        return string("count ", count)
    end
    function keep_same(value::T; same::T = 1)::String where {T}
        return show_value(same)
    end
    function keep_ones(value::T; count::Int = 1, others::Vector{T} = [1]) where {T}
        return string(count, show_value(others))
    end
    function use_count(value, other)
        return string(keep_count(value; count = 2), keep_count(value))
    end
    function use_same(value, other)
        return string(keep_same(value; same = value), keep_same(value))
    end
    function use_ones(value, other)
        return keep_ones(value; count = 2)
    end
    function use_keywords(value::T, other) where {T}
        return string(keep(value), keep(value; count = 3), keep(value; other = value), keep_array(value), keep_array(value; others = [value]), keep_type(value),
                      keep_type(value; type = Int))
    end
    function use_other_keyword(value, other)
        return keep(value; other = other)
    end
    function use_kept_result(value, other)
        # Another value than a number changes into no other type of the list.
        if value isa Number && other isa Number
            return string(show_value(keep_result(value)), show_value(keep_result(value; other = other)))
        end
        return string(show_value(keep_result(value)), show_value(keep_result(value; other = value)))
    end
    function give(value::T, item::T = value, count::Int = 2) where {T}
        return string(show_value(item), count)
    end
    function use_defaults(value::T, other) where {T}
        return string(give(value), give(hide(value), value), give(value, value, 3))
    end
    function use_other_default(value, other)
        return give(value, other)
    end
    function use_constructors(value, other)
        return string(show_value(Box(value)), show_value(Cell(value, 1)), show_value(Box(Box(other))))
    end
    function use_item_constructor(value::T, other) where {T}
        return show_value(Items(T[value], other))
    end
    function use_braces(value::T, other) where {T}
        return string(show_value(Held{T}(value)), show_value(Held{T}([value], 5)))
    end
    function use_other_braces(value::T, other) where {T}
        return show_value(Held{T}(other))
    end
    function run_action(action::Function, value)
        return action(value)
    end
    function close(value::T, other) where {T}
        test = item -> item isa T
        make = () -> Box{T}(value)
        outer = item -> (last -> last isa T && item isa T)
        run_again = run_action(test, other)
        return string(test(value), test(other), run_again === test(other), show_value(make()), outer(value)(other), outer(value)(value))
    end
    function make_test(value::T) where {T}
        return item -> item isa T
    end
    function close_later(value, other)
        first = make_test(value)
        second = make_test(other)
        return string(first(value) === true, first(other) === true, second(value) === true, hide(first) === hide(make_test(value)), hide(first) === hide(second))
    end
    function (box::Box{T})(item::T) where {T}
        return show_value(item)
    end
    function (cell::Cell{T})(item) where {T}
        return string(item isa T, cell.size)
    end
    function call_values(value, other)
        return string(hide(Box(value))(value)::String, hide(Cell(value, 3))(other)::String)
    end
    function call_other_value(value, other)
        return hide(Box(value))(other)::String
    end
    function make_held(value::T) where {T}
        return Held{T}(value)
    end
    function Nested{T,S}(value::T) where {T,S}
        return Nested{T,S}(Box{T}(value), Cell{Vector{S}}(S[], 1), nothing)
    end
    function use_own_constructor(value::T, other::S) where {T,S}
        return string(show_value(Nested{T,S}(value)), show_value(Nested{T,S}(Box{T}(value), Cell{Vector{S}}([other], 2), Box{S}(other))))
    end
    function use_functions(value, other)
        return string(show_value(run_action(make_held, value)), show_value(hide(make_held)(other)))
    end
    function accept(value::Int)
        return 1
    end
    function accept(values::Vector{T}, value::T) where {T}
        return 2
    end
    function has_methods(value::T, other::S) where {T,S}
        return string(hasmethod(accept, Tuple{T}), hasmethod(accept, Tuple{T,S}), hasmethod(accept, Tuple{Vector{T},S}))
    end
    function find_type(value::T) where {T}
        return T
    end
    function is_int(type)
        return type === Int
    end
    function use_type(value::T, other) where {T}
        type = T
        return string(type === T, type === Int, is_int(T), T == Int, find_type(value) === T, find_type(other) === T)
    end
    """
const OTHER_FUNCTIONS = ("use_keywords", "use_other_keyword", "use_kept_result", "use_defaults", "use_other_default", "use_constructors", "use_item_constructor", "use_braces", "use_other_braces",
                         "use_own_constructor", "close", "close_later", "call_values", "call_other_value", "use_functions", "has_methods", "use_type", "use_count", "use_same", "use_ones")
const OTHER_CALLS = ["$name(hide($value), hide($other))" for (index, name) in enumerate(OTHER_FUNCTIONS)
                     for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); shuffle(Xoshiro(100 + index), MADE_PAIRS)[1:40]]]

@testset "each way to a method with type parameters runs its general code" begin
    @test find_call_differences(OTHER_WAYS, OTHER_CALLS) == []
end

# A constructor calls a type in braces with a value of the type `Any`: `Held{T}(value)` with the `T` of the constructor itself, of the method around the call, and with an exact type.
const HELD_VALUES = SHOWN_TYPES * """
    abstract type AbstractHeld end
    mutable struct Held{T} <: AbstractHeld
        value::T
        count::Int
        function Held{T}(value) where {T}
            return new{T}(value, 0)
        end
    end
    mutable struct Late{T} <: AbstractHeld
        value::Any
        make::Function
        function Late{T}(make::Function) where {T}
            return new{T}(nothing, make)
        end
    end
    function show_content(held::Held)::String
        return string("(", show_value(held.value), held.count, ")")
    end
    struct Row
        label::Held{Any}
        size::Held{Int}
        function Row(label, size)
            return new(Held{Any}(label), Held{Int}(size))
        end
    end
    struct Column{T}
        held::Held{T}
        function Column{T}(value) where {T}
            return new{T}(Held{T}(value))
        end
    end
    struct Table{T}
        held::Held{T}
        label::Held{Any}
        size::Int
        function Table(value::T, label; size = 1) where {T}
            return new{T}(Held{T}(value), Held{Any}(label), size)
        end
    end
    function make_row(value, other)
        row = Row(value, other)
        return string(show_value(row.label), show_value(row.size))
    end
    function make_number_column(value, other)
        return string(show_value(Column{Int}(value).held), show_value(Column{Any}(other).held), show_value(Column{Item}(Label(3)).held))
    end
    function make_column(value::T, other) where {T}
        return show_value(Column{T}(other).held)
    end
    function make_same_column(value::T, other) where {T}
        return show_value(Column{T}(value).held)
    end
    function make_table(value, other)
        table = Table(value, other; size = 3)
        return string(show_value(table.held), show_value(table.label), table.size)
    end
    function make_late(value::T, other) where {T}
        late = Late{T}(() -> other)
        return string(late isa Late{T}, show_value(late.make()), late.value === nothing)
    end
    """
const HELD_CALLS = ["$name(hide($value), hide($other))" for (index, name) in enumerate(("make_row", "make_number_column", "make_column", "make_same_column", "make_table", "make_late"))
                    for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); [(value, "1") for value in MADE_VALUES]; shuffle(Xoshiro(200 + index), MADE_PAIRS)[1:30]]]

@testset "a constructor calls a type in braces with a value whose type only the run knows" begin
    differences = find_call_differences(HELD_VALUES, HELD_CALLS)
    @test filter(((_, text),) -> !contains(text, "Giulia does not change a value of"), differences) == []
    @test length(differences) < 10
end

# The program of an instance can change, so a run there makes no type of its own. It finds each type of the program, also after an update.
@testset "a general code in an instance finds the types of the program after an update" begin
    with_new_server(mktempdir()) do send
        make_text(field, value, shown) = """
            struct Box{T}
                value::T$field
            end
            function make(value::T) where {T}
                return Box{T}(value$value)
            end
            function read(box::Box{T}) where {T}
                return string(box.value isa T, " ", box isa Box{Int}$shown)
            end
            """
        others = """
            function hide(value)::Any
                return value
            end
            function read_open(value)
                return read(hide(make(hide(value))))
            end
            function main()
                return nothing
            end
            """
        ask(call) = last(send("evaluate", "work", call))
        refusal = "\"outcome\": \"stopped\", \"reason\": \"a type that no text of the program names, in a run whose program can change, is not in the language yet"
        @test first(send("set", "main"; input = make_text("", "", "") * others)) == 0
        @test first(send("start", "main", "work")) == 0
        @test contains(ask("read_open(1)"), "\\\"true true\\\"") && contains(ask("read_open(\"a\")"), refusal)
        # A field more changes the value that a general code makes. `Box{String}` comes with the function that names it.
        @test first(send("set", "main"; input = make_text("\n    count::Int", ", 2", ", \" \", box.count") * "function read_text()\n    return read(hide(Box{String}(\"b\", 1)))\nend\n")) == 0
        @test first(send("update", "work")) == 0
        @test contains(ask("read_open(1)"), "\\\"true true 2\\\"") && contains(ask("read_text()"), "\\\"true false 1\\\"") && contains(ask("read_open(\"a\")"), "\\\"true false 2\\\"")
    end
end

# `DataType` is below `Type`, and `Type` is not below `DataType`, although each value of the type `Type` in the language is a `DataType`. The run process keeps this for the tests of a
# value, for the choice of a method, and for the unions that it makes.
const ABSTRACT_TYPE_PROGRAM = """
    struct Box{T}
        value::T
    end
    struct Two{A,B}
        first::A
        second::B
    end
    function hide(value::Any)::Any
        return value
    end
    function test_value(value)
        return string(value isa Box{<:DataType}, " ", value isa Box{<:Type}, " ", value isa Box{Type}, " ", value isa Box{DataType}, " ", value isa Box{<:Union{Nothing,DataType}}, " ",
                      value isa Box{<:Union{Nothing,Type}}, " ", value isa Vector{<:DataType}, " ", value isa Vector{<:Type}, " ", value isa Two{<:DataType,Int})
    end
    function choose(value)
        return "a value"
    end
    function choose(box::Box{T}) where {T<:Type}
        return "a type"
    end
    function choose(box::Box{T}) where {T<:DataType}
        return "a data type"
    end
    function compare(a, b)
        return "different"
    end
    function compare(a::Box{S}, b::Box{T}) where {T,S<:T}
        return "below"
    end
    function compare(a::Box{T}, b::Box{T}) where {T}
        return "the same"
    end
    function test_union(box::Box{T}, other) where {T}
        made = Box{Union{Nothing,T}}(nothing)
        open = hide(made)
        return string(open isa Box{Union{Nothing,Type}}, " ", open isa Box{Union{Nothing,DataType}}, " ", open isa Box{Any}, " ", hide(Box{T}(box.value)) isa Box{DataType}, " ",
                      other isa Box{Union{Nothing,T}}, " ", other isa T)
    end
    """
const ABSTRACT_TYPE_VALUES = ["Box{Type}(Int)", "Box{DataType}(Int)", "Box{Any}(Int)", "Box{Union{Nothing,Type}}(Int)", "Box{Union{Nothing,DataType}}(Int)", "Box{Int}(1)", "Box{Nothing}(nothing)",
                              "Type[Int]", "DataType[Int]", "Two{Type,Int}(Int, 1)", "Two{DataType,Int}(Int, 1)", "Int"]
const ABSTRACT_TYPE_CALLS = [["$name(hide($value))" for name in ("test_value", "choose") for value in ABSTRACT_TYPE_VALUES];
                             ["$name(hide($value), hide($other))" for name in ("compare", "test_union") for value in ABSTRACT_TYPE_VALUES[1:7] for other in ABSTRACT_TYPE_VALUES]]

@testset "the type Type is not below DataType in a run" begin
    @test find_call_differences(ABSTRACT_TYPE_PROGRAM, ABSTRACT_TYPE_CALLS) == []
end

# In a general code, `new{T}()` leaves fields without a value, and only the run knows which of them are `nothing` or 0. A new array has the same elements. The body of the try reads a
# field whose value is absent.
const EMPTY_PROGRAM = SHOWN_TYPES * """
    mutable struct Slot{T}
        value::T
        other::Union{Nothing,T}
        items::Vector{T}
        pair::Union{Nothing,Int,T}
        size::Int
        function Slot{T}() where {T}
            slot = new{T}()
            slot.size = 5
            return slot
        end
        function Slot{T}(value) where {T}
            return new{T}(value)
        end
        function Slot{T}(value, other) where {T}
            slot = new{T}(value, other)
            slot.size = 7
            slot.items = T[value]
            return slot
        end
    end
    maintains(Slot, slot -> slot.size < 9)
    function read_field(slot, name)
        try
            if name == "value"
                return show_value(slot.value)
            elseif name == "other"
                return show_value(slot.other)
            elseif name == "pair"
                return show_value(slot.pair)
            end
            return show_value(slot.items)
        catch exception
            return string("caught ", exception isa UndefRefError)
        end
    end
    function read_empty(value::T) where {T}
        slot = Slot{T}()
        text = string(isdefined(slot, :value), isdefined(slot, :other), isdefined(slot, :items), isdefined(slot, :pair), slot.size)
        text = string(text, read_field(slot, "other"), read_field(slot, "items"), read_field(slot, "pair"))
        if !isdefined(slot, :value)
            text = string(text, read_field(slot, "value"))
        end
        slot.value = value
        slot.other = value
        slot.pair = 3
        slot.items = [value]
        return string(text, read_field(slot, "value"), read_field(slot, "other"), read_field(slot, "items"), read_field(slot, "pair"), slot isa Slot{T})
    end
    function read_first(value::T, other) where {T}
        slot = Slot{T}(value)
        filled = Slot{T}(value, other)
        return string(read_field(slot, "value"), read_field(slot, "other"), read_field(slot, "pair"), read_field(filled, "other"), read_field(filled, "items"), filled.size)
    end
    function read_array(value::T) where {T}
        items = Vector{Union{Nothing,T}}(undef, 2)
        items[1] = value
        text = show_value(items[1])
        try
            text = string(text, show_value(items[2]))
        catch exception
            text = string(text, "caught ", exception isa UndefRefError)
        end
        return text
    end
    mutable struct Counted{T}
        value::T
        count::Int
        function Counted{T}(value) where {T}
            return new{T}(value)
        end
        function Counted{T}(value, count::Int) where {T}
            counted = new{T}(value)
            counted.count = count
            return counted
        end
    end
    maintains(Counted, counted -> counted.count > 0)
    function change_slot(value::T, size::Int) where {T}
        slot = Slot{T}()
        slot.size = size
        return string(slot.size)
    end
    function count_value(value::T, count::Int) where {T}
        if count < 0
            return string(Counted{T}(value).count)
        end
        return string(Counted{T}(value, count).count)
    end
    function run_condition(text::String)
        if text == "change"
            return change_slot(hide(text), 8)
        elseif text == "broken change"
            return change_slot(hide(1), 9)
        elseif text == "count"
            return count_value(hide(text), 3)
        elseif text == "broken count"
            return count_value(hide(text), 0)
        end
        return count_value(hide(1), -1)
    end
    """
# In Julia, a field of the type `Box{Union{Nothing,Int}}` that nobody wrote has a value with any bits.
const EMPTY_VALUES = filter(!=("Box{Union{Nothing,Int}}(1)"), MADE_VALUES)
const EMPTY_CALLS = [["$name(hide($value))" for name in ("read_empty", "read_array") for value in EMPTY_VALUES];
                     ["read_first(hide($value), hide($other))" for value in EMPTY_VALUES for other in (value, "nothing")]]

@testset "a general code leaves fields and elements without a value" begin
    @test find_call_differences(EMPTY_PROGRAM, EMPTY_CALLS) == []
    withenv(() -> (@test find_call_differences(EMPTY_PROGRAM, EMPTY_CALLS[1:12]) == []), "GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")
    results = [result.text for result in run_calls(compile_program(EMPTY_PROGRAM), ["run_condition" => text for text in ("change", "count", "broken change", "broken count", "broken new")])]
    @test results[1:2] == ["8", "3"]
    @test contains(results[3], "broke `slot.size < 9` of `Slot`, with slot = Slot{Int64}(") && contains(results[4], "broke `counted.count > 0` of `Counted`, with counted = Counted{String}(")
    @test contains(results[5], "broke `counted.count > 0` of `Counted`, with counted = Counted{Int64}(1, 0)")
end

# A call of a function that is a value, whose methods have a type with an open part, such as `Vector`, `Box{<:Real}` and `Union{Nothing,Vector}`. No type parameter of a method names this
# part, and the run process finds the method for each type that it accepts.
const LIMIT_FORMS = """
    struct Box{T}
        value::T
    end
    struct Label
        size::Int
    end
    function hide(value)::Any
        return value
    end
    function apply(action, value)::String
        return action(value)::String
    end
    function apply_two(action, value, other)::String
        return action(value, other)::String
    end
    function measure_box(box::Box{<:Real})
        return "a limit"
    end
    function measure_box(box::Box{Int})
        return "Box{Int}"
    end
    function measure_box(text::String)
        return "String"
    end
    function measure_array(values::Vector{<:Real})
        return "a limit"
    end
    function measure_array(values::Vector{Int})
        return "Vector{Int}"
    end
    function measure_array(value)
        return "Any"
    end
    function measure_plain_array(values::Vector)
        return "a limit"
    end
    function measure_plain_array(number::Int)
        return "Int"
    end
    function measure_union(value::Union{Int,Box{<:Box}})
        if value isa Int
            return "Int"
        end
        return "a limit"
    end
    function measure_union(text::String)
        return "String"
    end
    function measure_alone(box::Box{<:Real})
        return "alone"
    end
    function measure_two(box::Box{<:Real}, number::Int)
        return "a limit"
    end
    function measure_two(number::Int, box::Box{<:Real})
        return "a limit"
    end
    function measure_two(value, other)
        return "Any"
    end
    struct Scale
        size::Int
    end
    function (scale::Scale)(box::Box{<:Real})
        return "a limit"
    end
    function (scale::Scale)(text::String)
        return "String"
    end
    function Base.length(box::Box{<:Real})
        return "a limit"
    end
    function Base.length(label::Label)
        return "Label"
    end
    function count_all(values::Vector)
        return string(length(values), " elements")
    end
    function count_all(value)
        return "Any"
    end
    function measure_maybe(value::Union{Nothing,Vector})
        if value === nothing
            return "nothing"
        end
        return string(length(value), " elements")
    end
    function measure_maybe(value::Union{Nothing,Vector{Int}}, other)
        return "two values"
    end
    """
const LIMIT_VALUES = ["Box{Int}(1)", "Box{Float64}(1.5)", "Box{String}(\"a\")", "Box{Box{Int}}(Box{Int}(1))", "[1]", "[1.5]", "[\"a\"]", "\"a\"", "1", "nothing", "Label(1)"]
const LIMIT_CALLS = [["apply($action, hide($value))" for action in ("measure_box", "measure_array", "measure_plain_array", "measure_union", "measure_alone", "Scale(1)", "count_all", "measure_maybe") for value in LIMIT_VALUES];
                     ["apply(length, hide($value))" for value in LIMIT_VALUES[[1, 2, 3, 5, 11]]];
                     ["apply_two(measure_two, hide($value), hide($other))" for value in LIMIT_VALUES[[1, 2, 3, 9]] for other in LIMIT_VALUES[[1, 2, 3, 9]]]]

@testset "the call of a value selects a method whose type has an open part" begin
    @test find_call_differences(LIMIT_FORMS, LIMIT_CALLS) == []
end

"The general codes that the calls of a program reach, without an answer about one of their facts."
function find_missing_facts(definitions, calls)
    text, _ = make_call_program(definitions, calls)
    slots = filter(contains(" where {*"), collect(keys(compile_program(text).slot_numbers)))
    slots = filter(slot -> !startswith(slot, r"(select|methods|open|called|forms) "), slots)
    @test !isempty(slots)
    program = ask_about(text)
    kinds = (Compiler.ASK_LOCAL_FACTS, Compiler.ASK_SUMMARY, Compiler.ASK_CHANGED_READS, Compiler.ASK_TRACED_CODE)
    return [(slot, kind, exception) for slot in slots for kind in kinds for exception in [find_answer_fault(program, kind, slot)] if exception !== nothing]
end

"The exception of a question, or `nothing`."
function find_answer_fault(program, kind, slot)
    try
        get_answer(program, kind, slot)
        return nothing
    catch exception
        return sprint(showerror, exception)
    end
end

@testset "the compiler finds the facts of each general code" begin
    @test find_missing_facts(GENERAL_PROGRAM, GENERAL_CALLS[1:7:end]) == []
    @test find_missing_facts(MADE_TYPES, MADE_CALLS[1:7:end]) == []
    @test find_missing_facts(OTHER_WAYS, OTHER_CALLS[1:7:end]) == []
    @test find_missing_facts(HELD_VALUES, HELD_CALLS[1:7:end]) == []
    @test find_missing_facts(EMPTY_PROGRAM, EMPTY_CALLS) == []
end
