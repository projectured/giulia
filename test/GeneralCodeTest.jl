# General codes: a call with a value of an open type selects a method with type parameters when the program runs, and its code runs for each list of types. Each call is
# compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "NewServerUse")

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
    @test !isempty(differences) && all(contains(NO_WINNER_FACT), last.(differences))
end

# An abstract type has methods as a function does, and no value of its own.
const HOLDER_PROGRAM = """
    abstract type Holder{T} end
    struct Held{T} <: Holder{T}
        value::T
    end
    function hide(value::Any)::Any
        return value
    end
    function Holder(value::T) where {T}
        return Held{T}(value)
    end
    function Holder{T}(first, second) where {T}
        return Held{T}(first + second)
    end
    function Holder{Int}(text::String)
        return Held{Int}(ncodeunits(text))
    end
    function make_like(value::T, other) where {T}
        return Holder{T}(value, other)
    end
    function get_held(holder::Holder{Int})
        return holder.value
    end
    """
const HOLDER_CALLS = ["Holder(3).value", "Holder(2.5) isa Held{Float64}", "Holder{Float64}(1, 2).value", "Holder{Float64}(1, 2) isa Held{Float64}", "Holder{Int}(\"abc\").value",
                      "hide(Holder(hide(2.5))) isa Held{Float64}", "hide(Holder{Float64}(hide(3), 1)) isa Held{Float64}", "make_like(2, 3) isa Held{Int}", "get_held(Holder(4))",
                      "hasmethod(Holder, Tuple{Int})", "hasmethod(Holder, Tuple{Int,Int,Int})"]

@testset "the methods of an abstract type are those of stock Julia" begin
    @test find_call_differences(HOLDER_PROGRAM, ["string($call)" for call in HOLDER_CALLS]) == []
    @test only(find_errors(ask_about(HOLDER_PROGRAM * "function use()\n return Holder(1, 2, 3)\nend")))[3] == "there is no Holder(Int, Int, Int); Holder exists as Holder(Any)"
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
    @test contains(last(only(differences)), NO_WINNER_FACT)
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
    bodies = ("text2 = string(T)", "action = (other::T) -> 1", "other = invoke(hide, Tuple{T}, value)")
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
    @test withenv(() -> find_call_differences(WALKS, calls), "GIULIA_SEARCH_EACH" => "1") == []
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
            function make_again(value, count::Int)
                for step in 1:count
                    value = make(value)
                end
                return string(value isa Box)
            end
            function main()
                return nothing
            end
            """
        ask(call) = last(send("evaluate", "work", call))
        refusal = "\"outcome\": \"stopped\", \"reason\": \"a type that no code of this run names, in a run whose program can change, is not in the language yet"
        @test first(send("set", "main"; input = make_text("", "", "") * others)) == 0
        @test first(send("start", "main", "work")) == 0
        @test contains(ask("read_open(1)"), "\\\"true true\\\"") && contains(ask("read_open(\"a\")"), refusal)
        @test contains(ask("make_again(1, 60)"), refusal) && contains(ask("read_open(1)"), "\\\"true true\\\"")
        # A field more changes the value that a general code makes. `Box{String}` comes with the function that names it.
        @test first(send("set", "main"; input = make_text("\n    count::Int", ", 2", ", \" \", box.count") * "function read_text()\n    return read(hide(Box{String}(\"b\", 1)))\nend\n")) == 0
        @test first(send("update", "work")) == 0
        # The code of a function comes with its first call, so before this call no code of the run names the type.
        @test contains(ask("read_open(\"a\")"), refusal)
        @test contains(ask("read_open(1)"), "\\\"true true 2\\\"") && contains(ask("read_text()"), "\\\"true false 1\\\"") && contains(ask("read_open(\"a\")"), "\\\"true false 2\\\"")
    end
end

# `DataType` is below `Type`, and `Type` is not below `DataType`, because the `UnionAll` `NamedTuple` is a value of `Type` too. The run process keeps this for the tests of a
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
                              "Type[Int]", "DataType[Int]", "Two{Type,Int}(Int, 1)", "Two{DataType,Int}(Int, 1)", "Int", "NamedTuple", "Box{UnionAll}(NamedTuple)", "Box{Type}(NamedTuple)", "UnionAll[NamedTuple]"]
const ABSTRACT_TYPE_CALLS = [["$name(hide($value))" for name in ("test_value", "choose") for value in ABSTRACT_TYPE_VALUES];
                             ["$name(hide($value), hide($other))" for name in ("compare", "test_union") for value in ABSTRACT_TYPE_VALUES[1:7] for other in ABSTRACT_TYPE_VALUES]]

@testset "the type Type is not below DataType in a run" begin
    @test find_call_differences(ABSTRACT_TYPE_PROGRAM, ABSTRACT_TYPE_CALLS) == []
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

@testset "the compiler finds the facts of each general code" begin
    @test find_missing_facts(GENERAL_PROGRAM, GENERAL_CALLS[1:7:end]) == []
end

# A line `precompile` gives a method an exact code for one list of types. The call takes this code when it selects the method for values of these types, and its results stay the same.
"The text of the type of a value, as a line `precompile` names it, or `nothing` for a closure, whose type no text names."
function write_line_type(program_module, expression)
    value = Core.eval(program_module, expression)
    value isa Function && return startswith(string(nameof(value)), '#') ? nothing : "typeof($(nameof(value)))"
    return replace(repr(typeof(value); context = :module => program_module), "Int64" => "Int", ", " => ",")
end

read_function(program, slot) = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot))
is_line_code(slot) = contains(slot, ") where {") && !contains(slot, "*}")

"The lines `precompile` for the types of the values of each call, without those that the compiler refuses."
function make_call_lines(definitions, calls)
    program_module = define_in_julia(definitions)
    lines = Dict{String,String}()
    for call in Meta.parse.(calls)
        types = [write_line_type(program_module, argument) for argument in call.args[2:end] if !Meta.isexpr(argument, (:parameters, :kw))]
        any(isnothing, types) && continue
        name = string(call.args[1])
        lines["precompile($(join([name; types], ", ")))"] = "precompile($name, ($(join(types, ", "))$(length(types) == 1 ? "," : "")))\n"
    end
    program = ask_about(definitions * join(values(lines)))
    return [lines[slot] for slot in sort!(collect(keys(lines))) if Compiler.is_function_valid(read_function(program, slot))]
end

"""
The calls whose result is not that of stock Julia when the program has these lines `precompile`, and the exact codes that run only with the lines. The slot of the entry of such a code
says whether it gives its result in a box, which is no part of the name here.
"""
function compare_calls_with_lines(definitions, lines, calls)
    text, runs = make_call_program(definitions * join(lines), calls)
    program = compile_program(text)
    list_codes(program) = Set(replace(slot, r"^(open|boxed) " => "") for result in run_calls(program, runs) for slot in result.used_slots if is_line_code(slot))
    codes = setdiff(list_codes(program), list_codes(compile_program(first(make_call_program(definitions, calls)))))
    differences = [calls[parse(Int, chopprefix(call, "run_"))] => result.text for ((call, _), _, result) in find_differences(program, text, runs)]
    return differences, sort!(collect(codes))
end

"Lines for the operators and the functions of `Base` that `GENERAL_OPERATIONS` calls inside its own functions."
const OPERATION_LINES = """
precompile(+, (Box{Int}, Int))
precompile(+, (Box{Any}, Int))
precompile(+, (Box{Int}, Box{Int}))
precompile(==, (Box{Int}, Box{Int}))
precompile(length, (Box{Int},))
precompile(length, (Box{Any},))
precompile(getindex, (Box{Int}, Int))
""" |> text -> split(text, '\n'; keepempty = false) .* "\n"

# The code of a line makes a closure with a type of its own, so the caller can not take the type of the closure from the general code (fault 548).
@testset "a closure from the exact code of a line" begin
    definitions = """
        struct Holder{F}
            read::F
        end
        function hide(value::Any)::Any
            return value
        end
        function make_simple(value::T) where {T}
            return () -> value
        end
        function make_holder(value::T) where {T}
            return Holder(() -> value)
        end
        function make_pair(value::T) where {T}
            return (() -> value, 1)
        end
        function make_choice(value::T) where {T}
            return value === 1 ? (() -> value) : (() -> (value, 1))
        end
        function make_nested(value::T) where {T}
            return () -> make_simple(hide(value))
        end
        function make_named(value::T; text = "a") where {T}
            return () -> (value, text)
        end
        """
    makers = ["make_simple", "make_holder", "make_pair", "make_choice", "make_nested", "make_named"]
    lines = ["precompile($maker, (Int,))\n" for maker in makers]
    calls = ["string($call)" for value in ("1", "2", "\"a\"") for call in ("make_simple(hide($value))()", "make_holder(hide($value)).read()", "make_pair(hide($value))[1]()", "make_choice(hide($value))()",
                                                                           "make_nested(hide($value))()()", "make_named(hide($value))()", "make_named(hide($value); text = \"b\")()")]
    differences, codes = compare_calls_with_lines(definitions, lines, calls)
    @test differences == []
    @test filter(startswith("make_"), codes) == sort!(["make_named(Any; text::Any) where {Int}"; ["$maker(Any) where {Int}" for maker in makers]])
end

@testset "a call takes the exact code of a line precompile" begin
    for (definitions, calls) in ((GENERAL_PROGRAM, GENERAL_CALLS), (GENERAL_OPERATIONS, GENERAL_OPERATION_CALLS), (GENERAL_ARRAYS, ARRAY_CALLS), (ABSTRACT_TYPE_PROGRAM, ABSTRACT_TYPE_CALLS))
        lines = make_call_lines(definitions, calls)
        definitions === GENERAL_OPERATIONS && append!(lines, OPERATION_LINES)
        differences, codes = compare_calls_with_lines(definitions, lines, calls)
        @test differences == find_call_differences(definitions, calls)
        @test !isempty(codes)
    end
end

const LINE_PROGRAM = """
    struct Cell{T}
        value::T
    end
    function hide(value::Any)::Any
        return value
    end
    function peek(cell::Cell{T}) where {T}
        return cell.value
    end
    function measure(cell::Cell{T}) where {T}
        return ncodeunits(cell.value)
    end
    function count_parts(parts::T) where {T}
        return length(parts)
    end
    function show_type(value::T) where {T}
        return string(T, " ", T[value])
    end
    function make_reader(value::T) where {T}
        return () -> (value, T)
    end
    function read_later(value)
        return string(make_reader(value)())
    end
    function find_later(cell::Cell{T}, place) where {T}
        return string(T, cell.value, place)
    end
    function take(count::Int, value::T; text::String = "x") where {T}
        return text
    end
    function increase(value::Int)
        return value + 1
    end
    function apply_later(compute::Function, cell::Cell{T}) where {T}
        return string(compute(cell.value))
    end
    function show_result(compute::F) where {F}
        return string(compute(1))
    end
    """

# Only the type parameters choose the code, so a line for one function gives a code to the calls with each function, also with a closure.
@testset "a line that names a function" begin
    lines = ["precompile(apply_later, (typeof(increase), Cell{Int}))\n"]
    for compute in ("increase", "hide(increase)", "hide(-)", "value -> 5", "hide(value -> value - 1)")
        @test compare_calls_with_lines(LINE_PROGRAM, lines, ["apply_later($compute, hide(Cell{Int}(1)))"]) == ([], ["apply_later(Function, Cell) where {Int}"])
    end
    @test compare_calls_with_lines(LINE_PROGRAM, lines, ["apply_later(length, hide(Cell{String}(\"a\")))"]) == ([], [])
    lines = ["precompile(show_result, (typeof(increase),))\n", "precompile(show_result, (typeof(-),))\n"]
    calls = ["show_result(hide(increase))", "show_result(hide(-))", "show_result(hide(value -> value))"]
    @test compare_calls_with_lines(LINE_PROGRAM, lines, calls) == ([], ["show_result(Any) where {Typeof {-}}", "show_result(Any) where {Typeof {increase}}"])
end

@testset "the exact codes that the lines give" begin
    list_codes(lines, calls) = compare_calls_with_lines(LINE_PROGRAM, lines, calls)
    @test list_codes([], ["string(peek(hide(Cell{Int}(1))))"]) == ([], [])
    calls = ["string(peek(hide(Cell{Int}(1))))", "string(peek(hide(Cell{Any}(1))))", "string(peek(hide(Cell{String}(\"x\"))))"]
    @test list_codes(["precompile(peek, (Cell{Int},))\n", "precompile(peek, (Cell{Any},))\n"], calls) == ([], ["peek(Cell) where {Any}", "peek(Cell) where {Int}"])
    # The keyword arguments are no part of the list, so the code for all of them takes the types of the line too.
    calls = ["take(1, hide(1))", "take(1, hide(1); text = \"y\")", "take(hide(1), hide(\"z\"))"]
    @test list_codes(["precompile(take, (Int, Int))\n"], calls) == ([], ["take(Int, Any) where {Int}", "take(Int, Any; text::String) where {Int}"])
    # Only the places with a type parameter choose the code, so a line serves each type of the other values, also where the call knows that no `Int` comes there.
    calls = ["find_later(hide(Cell{Int}(1)), hide(2))", "find_later(hide(Cell{Int}(1)), hide(\"a\"))", "find_later(hide(Cell{Int}(1)), \"b\")"]
    @test list_codes(["precompile(find_later, (Cell{Int}, Int))\n"], calls) == ([], ["find_later(Cell, Any) where {Int}"])
    @test list_codes(["precompile(find_later, (Cell{Int}, Int))\n"], calls[3:3]) == ([], ["find_later(Cell, Any) where {Int}"])
end

@testset "a type parameter as a value in the exact code of a line" begin
    types = ["Int", "Cell{Any}", "Vector{Any}", "Cell{Tuple{Int,Int}}", "Nothing"]
    values = ["1", "Cell{Any}(1)", "Any[1]", "Cell{Tuple{Int,Int}}((1, 2))", "nothing"]
    lines = ["precompile($name, ($type,))\n" for name in ("show_type", "make_reader") for type in types]
    differences, codes = compare_calls_with_lines(LINE_PROGRAM, lines, ["$name(hide($value))" for name in ("show_type", "read_later") for value in values])
    @test differences == []
    @test filter(startswith(r"show_type|make_reader"), codes) == sort!(["$name(Any) where {$type}" for name in ("show_type", "make_reader") for type in types])
end

# The run selects a code of a line without the types in a tuple, so it knows only `Tuple` for the `T` of a value `(1, 2)`. A code for `Tuple` would show another type than Julia where the method uses `T` itself.
@testset "a line for a tuple" begin
    types = ["Tuple{Int,Int}", "@NamedTuple{a::Int}"]
    write_lines(name) = ["precompile($name, ($type,))\n" for type in types]
    calls = ["string(count_parts(hide($value)))" for value in ("(1, 2)", "(3, \"b\", 4)", "(a = 1,)", "(b = \"c\", d = 2)")]
    definitions = "function read_part(value::T)::T where {T}\n    return value\nend\n"
    lines = [write_lines("count_parts"); write_lines("read_part")]
    @test compare_calls_with_lines(LINE_PROGRAM * definitions, lines, calls) == ([], ["count_parts(Any) where {NamedTuple}", "count_parts(Any) where {Tuple}"])
    program = ask_about(LINE_PROGRAM * definitions * join([lines; write_lines("show_type")]))
    expected = "a call that has the tuple as a value of an open type, such as `Any`, runs the general code in place of this one, because the run selects such a code without the types in a tuple"
    slots = String.(split(get_answer(program, Compiler.ASK_METHODS, "precompile"), '\n'))
    @test length(slots) == 6 && all(slot -> read_function(program, slot).warning_messages == (contains(slot, "count_parts") ? [] : [expected]), slots)
    @test get_answer(program, Compiler.ASK_LINE_CALLS, "count_parts(Any)") == "count_parts(NamedTuple{:a,Tuple{Int}})\n count_parts(NamedTuple)\ncount_parts(Tuple{Int,Int})\n count_parts(Tuple)"
    # An error in another function blocks the code for the types of the run, here because `==` of two values of open types can run this function. The line has no warning about it.
    compare(body) = ask_about("struct Box\n    size::Int\nend\nfunction Base.:(==)(one::Box, other::Box)\n$(body)    return one.size == other.size\nend\n" *
                              "function is_same(value::T) where {T}\n    return string(value == value)\nend\nprecompile(is_same, (Tuple{Int,Int},))\n")
    for (body, calls) in ("" => "is_same(Tuple{Int,Int})\n is_same(Tuple)", "    missing_function()\n" => "is_same(Tuple{Int,Int})")
        program = compare(body)
        @test first.(find_errors(program)) == (body == "" ? [] : ["==(Box, Box)"])
        @test read_function(program, "precompile(is_same, Tuple{Int,Int})").warning_messages == []
        @test get_answer(program, Compiler.ASK_LINE_CALLS, "is_same(Any)") == calls
    end
    # A tuple inside another type, and a tuple in a place that is no type parameter, give the code.
    lines = ["precompile(peek, (Cell{Tuple{Int,Int}},))\n", "precompile(find_later, (Cell{Int}, Tuple{Int,Int}))\n"]
    calls = ["string(peek(hide(Cell{Tuple{Int,Int}}((1, 2)))))", "find_later(hide(Cell{Int}(1)), hide((1, 2)))"]
    @test compare_calls_with_lines(LINE_PROGRAM, lines, calls) == ([], ["find_later(Cell, Any) where {Int}", "peek(Cell) where {Tuple{Int,Int}}"])
end

@testset "a line and the errors of its method" begin
    # A step that stops the run in the exact code: the general code throws the exception of Julia, and it walks over a number, as Julia does.
    definitions = """
        function count_items(cell::Cell{T}) where {T}
            count = 0
            for item in cell.value
                count = count + 1
            end
            return count
        end
        function try_measure(cell)
            try
                return string(measure(cell))
            catch exception
                return string(typeof(exception))
            end
        end
        """
    lines = ["precompile($name, (Cell{$type},))\n" for name in ("measure", "count_items") for type in ("Int", "String")]
    calls = ["try_measure(hide(Cell{Int}(1)))", "try_measure(hide(Cell{String}(\"abc\")))", "string(count_items(hide(Cell{Int}(1))))", "string(count_items(hide(Cell{String}(\"abc\"))))"]
    @test compare_calls_with_lines(LINE_PROGRAM * definitions, lines, calls) == ([], ["count_items(Cell) where {String}", "measure(Cell) where {String}"])
    program = ask_about(LINE_PROGRAM * definitions * join(lines))
    list_warnings(slot) = read_function(program, slot).warning_messages
    @test list_warnings("precompile(count_items, Cell{Int})") == list_warnings("precompile(measure, Cell{Int})") ==
          ["the code for these types has a step that stops the run, so a call that selects its method in the run keeps the general code"]
    @test list_warnings("precompile(count_items, Cell{String})") == list_warnings("precompile(measure, Cell{String})") == []
    # An error of the method blocks the line, as it blocks each caller.
    program = ask_about(LINE_PROGRAM * "function broken(cell::Cell{T}) where {T}\n    return missing_function(cell)\nend\nprecompile(broken, (Cell{Int},))\n")
    @test first.(find_errors(program)) == ["broken(Cell)"]
    @test program.names.texts[read_function(program, "precompile(broken, Cell{Int})").obstacle] == "broken(Cell)"
    @test get_answer(program, Compiler.ASK_LINE_CALLS, "broken(Cell)") == ""
    # With a written result type, the caller of a function with an error is not blocked, and neither is the line. The function has the error, and the line has no warning about it.
    program = ask_about(LINE_PROGRAM * "function broken(value::Int)\n    return missing_function(value)\nend\nfunction describe(cell::Cell{T})::String where {T}\n    return broken(cell.value)\nend\n" *
                        "precompile(describe, (Cell{Int},))\n")
    @test first.(find_errors(program)) == ["broken(Int)"]
    line = read_function(program, "precompile(describe, Cell{Int})")
    @test line.result_type != 0 && isempty(line.warning_messages)
    @test get_answer(program, Compiler.ASK_LINE_CALLS, "describe(Cell)") == ""
    # The same holds for an error in the method of the line itself.
    program = ask_about(LINE_PROGRAM * "function describe(cell::Cell{T})::String where {T}\n    missing_function(1)\n    return \"a\"\nend\nprecompile(describe, (Cell{Int},))\n")
    @test first.(find_errors(program)) == ["describe(Cell)"]
    line = read_function(program, "precompile(describe, Cell{Int})")
    @test line.result_type != 0 && isempty(line.warning_messages)
    # Without an error in the program, the line keeps its warning, also when it is a call of another function that takes no value of these types.
    program = ask_about(LINE_PROGRAM * "function take_text(text::String)\n    return text\nend\nfunction describe(cell::Cell{T})::String where {T}\n    return take_text(cell.value)\nend\n" *
                        "precompile(describe, (Cell{Int},))\nprecompile(describe, (Cell{String},))\n")
    @test find_errors(program) == []
    @test read_function(program, "precompile(describe, Cell{Int})").warning_messages ==
          ["the code for these types has a step that stops the run, so a call that selects its method in the run keeps the general code"]
    @test read_function(program, "precompile(describe, Cell{String})").warning_messages == []
end

@testset "at most $(Compiler.LINE_CODE_LIMIT) lines give a method an exact code" begin
    types = ["Int", "Int8", "Int16", "Int32", "UInt64", "UInt8", "UInt16", "UInt32", "Float64", "Float32", "Bool", "Char", "String", "Symbol", "Nothing", "Vector{Int}", "Vector{String}"]
    values = ["1", "Int8(1)", "Int16(1)", "Int32(1)", "UInt64(1)", "UInt8(1)", "UInt16(1)", "UInt32(1)", "1.5", "1.5f0", "true", "'a'", "\"x\"", ":a", "nothing", "[1]", "[\"x\"]"]
    definitions = """
        function hide(value::Any)::Any
            return value
        end
        function pair(first::T, second::S) where {T,S}
            return first isa T && second isa S
        end
        """
    lines = ["precompile(pair, ($first, $second))\n" for first in types for second in types]
    program = ask_about(definitions * join(lines))
    slots = split(get_answer(program, Compiler.ASK_METHODS, "precompile"), '\n')
    @test length(slots) == length(lines) > Compiler.LINE_CODE_LIMIT
    warnings = [read_function(program, String(slot)).warning_messages for slot in slots]
    @test all(isempty, warnings[1:Compiler.LINE_CODE_LIMIT])
    expected = "pair(Any, Any) has 289 lines `precompile`, and at most 256 of them give it a code; this line gives none, so its calls run the general code"
    @test all(==([expected]), warnings[Compiler.LINE_CODE_LIMIT+1:end])
    calls = ["string(pair(hide($first), hide($second)))" for first in values for second in values]
    differences, codes = compare_calls_with_lines(definitions, lines, calls)
    @test differences == []
    @test length(codes) == Compiler.LINE_CODE_LIMIT
end
