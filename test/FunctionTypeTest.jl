# `typeof(f)` as a type: a method that selects by a function, and the type at each other place of a type. Each call is compared with stock Julia, with a function that the text names and with
# one that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "TypeParameterComparison")

const FUNCTION_PROGRAM = TEXT_FUNCTIONS * """
    struct Item
        size::Int
    end
    function double(value)
        return 2 * value
    end
    function half(value)
        return div(value, 2)
    end
    function triple(value::Int; more::Int = 0)
        return 3 * value + more
    end
    @noinline function hide(value)
        return value
    end
    """

# The methods of one function, for the order of the selection.
const PICK_METHODS = """
    function pick(value)
        return "any"
    end
    function pick(verb::Function)
        return "function"
    end
    function pick(::typeof(double))
        return "double"
    end
    function pick(::Union{typeof(half),typeof(triple)})
        return "half or triple"
    end
    function pick(verb::typeof(+))
        return string("plus ", verb(1, 2))
    end
    function pick(::typeof(<))
        return "less"
    end
    function pick(::typeof(length))
        return "length"
    end
    """
const PICKED = ["double", "half", "triple", "+", "-", "<", "<=", "length", "1", "\"a\"", "value -> value", "Item(1)", "nothing"]

@testset "a call selects the method of a function that is known in the text or in the run" begin
    calls = """
        function run_known(text::String)
            return string($(join(("pick($value)" for value in PICKED), ", \",\", ")))
        end
        function run_open(text::String)
            texts = String[]
            for value in Any[$(join(PICKED, ", "))]
                push!(texts, pick(value))
            end
            return join_texts(texts, ",")
        end
        function run_functions(text::String)
            texts = String[]
            for verb in Function[double, half, triple, +, <, length]
                push!(texts, pick(verb))
            end
            return join_texts(texts, ",")
        end
        """
    program = FUNCTION_PROGRAM * PICK_METHODS * calls
    @test find_errors(ask_about(program)) == []
    for is_direct in (false, true)
        @test find_differences(compile_program(program; is_direct), program, ["run_known" => "", "run_open" => "", "run_functions" => ""]) == []
    end
end

@testset "a call without a winner is an error, or it stops the run" begin
    methods = FUNCTION_PROGRAM * """
        function pick(verb::Function, value::Int)
            return 1
        end
        function pick(::typeof(double), value)
            return 2
        end
        """
    @test contains(only(last.(find_errors(ask_about(methods * "function run(text::String)\n return string(pick(double, 1))\nend")))), "none of them accepts fewer types")
    open_call = "function run(text::String)\n return string(pick(hide(half), 1), pick(hide(double), text), pick(hide(double), 1))\nend"
    @test find_differences(methods * open_call, ["run" => "a"]) == []
    # Here Julia takes the union. The language finds no winner, as for each union beside a type that is above only one of its members.
    text = FUNCTION_PROGRAM * "function pick(verb::Function)\n return 1\nend\nfunction pick(::Union{typeof(half),Int})\n return 2\nend\nfunction run(text::String)\n return pick(half)\nend"
    @test contains(only(last.(find_errors(ask_about(text)))), "none of them accepts fewer types")
end

# Each place where a type can stand, with a call that shows its meaning.
const PLACE_TEXTS = [
    "an argument with other arguments and keywords" => """
        function change(::typeof(double), items::Vector{Int}, index::Integer; count = 1)
            return string("double ", items[index], " ", count)
        end
        function change(::typeof(half), items::Vector{Int}, index::Integer, value = 7)
            return string("half ", items[index], " ", value)
        end
        function run(text::String)
            return string(change(double, [1, 2], 2), change(double, [1, 2], 1; count = 3), change(half, [5], 1), change(half, [5], 1, text), change(hide(double), [4], 1; count = 5))
        end
        """,
    "a result type" => """
        function find_verb()::typeof(double)
            return double
        end
        function find_other(value)::Union{Nothing,typeof(half)}
            if value isa Int
                return half
            end
            return nothing
        end
        function run(text::String)
            return string(find_verb()(4), find_other(1) === half, find_other(text) === nothing, find_verb() isa typeof(double))
        end
        """,
    "a field" => """
        struct Held
            verb::typeof(double)
            size::Int
        end
        mutable struct Open
            verb::Union{typeof(double),typeof(half)}
        end
        function run(text::String)
            held = Held(double, 3)
            open = Open(half)
            first = open.verb(held.size + 5)
            open.verb = double
            return string(held.verb(held.size), " ", first, " ", open.verb(first), " ", isbits(held))
        end
        """,
    "the braces of an array and of a struct" => """
        struct Box{T}
            value::T
        end
        function read_box(box::Box{typeof(double)})
            return "a box of double"
        end
        function read_box(box::Box{<:Function})
            return "a box of a function"
        end
        function read_box(box::Box)
            return "a box"
        end
        function run(text::String)
            verbs = Vector{typeof(double)}(undef, 1)
            verbs[1] = double
            push!(verbs, double)
            others = Union{typeof(double),typeof(half)}[half, double]
            return string(length(verbs), verbs[1](2), others[1](8), read_box(Box(double)), read_box(Box(half)), read_box(Box(1)), read_box(hide(Box(double))),
                          Box{typeof(half)}(half).value(6), verbs isa Vector{typeof(double)}, hide(others) isa Vector{typeof(double)})
        end
        """,
    "a tuple" => """
        function read_pair(pair::Tuple{typeof(double),Int})
            return pair[1](pair[2])
        end
        function read_named(pair::@NamedTuple{verb::typeof(half), size::Int})
            return pair.verb(pair.size)
        end
        function run(text::String)
            return string(read_pair((double, 4)), " ", read_named((verb = half, size = 10)), " ", (double, 1) isa Tuple{typeof(double),Int}, hide((half, 1)) isa Tuple{typeof(double),Int})
        end
        """,
    "behind `isa` and `::`" => """
        function read(value)
            value isa typeof(double) && return string("double ", value(2))
            value isa Union{typeof(half),Nothing} && return "half or nothing"
            return "other"
        end
        function change(value)
            return (value::typeof(double))(5)
        end
        function run(text::String)
            return string(read(double), read(half), read(nothing), read(triple), read(1), change(double), hide(double) isa typeof(double), hide(half) isa typeof(double))
        end
        """,
    "a value of another type behind `::`" => """
        function change(value)
            return (value::typeof(double))(5)
        end
        function run(text::String)
            return string(change(hide(half)))
        end
        """,
    "the limit of a type parameter" => """
        function apply(verb::F, value) where {F<:Union{typeof(double),typeof(half)}}
            return string("known ", verb(value))
        end
        function apply(verb::F, value) where {F}
            return "other"
        end
        function run(text::String)
            return string(apply(double, 4), apply(half, 4), apply(triple, 4), apply(hide(half), 6))
        end
        """,
    "the types of `hasmethod` and `invoke`" => """
        function change(::typeof(double), value::Int)
            return "double"
        end
        function change(::Function, value)
            return "function"
        end
        function run(text::String)
            return string(hasmethod(change, Tuple{typeof(double),Int}), hasmethod(change, Tuple{typeof(+),String}), hasmethod(change, Tuple{Int,Int}),
                          invoke(change, Tuple{typeof(double),Int}, double, 1), invoke(change, Tuple{Function,Any}, double, 1))
        end
        """,
    "the braces of `new`" => """
        struct Kept{F,T}
            verb::F
            value::T
            function Kept(value)
                return new{typeof(double),typeof(value)}(double, value)
            end
        end
        function run(text::String)
            return string(Kept(3).verb(Kept(3).value), Kept(text).value, Kept(1) isa Kept{typeof(double),Int})
        end
        """,
    "a closure" => """
        function run(text::String)
            verb = (change::typeof(double), value::Int) -> change(value)
            other = (value, change::typeof(half) = half) -> change(value)
            return string(verb(double, 5), other(10), other(20, hide(half)))
        end
        """,
    "a method with types in braces" => """
        struct Cell{T}
            value::T
        end
        function read_cell(::typeof(double), cell::Cell{T}) where {T}
            return string("double ", T === Int, cell.value)
        end
        function read_cell(verb::Function, cell::Cell{T}) where {T}
            return string("function ", T === Int, cell.value)
        end
        precompile(read_cell, (typeof(double), Cell{Int}))
        precompile(read_cell, (typeof(half), Cell{Int}))
        function run(text::String)
            return string(read_cell(double, Cell(1)), read_cell(half, Cell(text)), read_cell(hide(double), hide(Cell(2))), read_cell(hide(half), hide(Cell(3))))
        end
        """,
    "an argument with the name of the function" => """
        function name_it(double, ::typeof(double))
            return string("both ", double)
        end
        function name_it(double, other)
            return "one"
        end
        function run(text::String)
            return string(name_it(1, double), name_it(double, 1))
        end
        """,
    "the operators" => """
        struct Rule{F}
            compare::F
        end
        function name_it(::Union{typeof(<),typeof(<=)}, ::Vector{typeof(-)})
            return "less"
        end
        function name_it(::Union{Nothing,typeof(>),typeof(>=)}, ::Any)
            return "greater"
        end
        function name_it(verb::T, ::Any) where {T<:Union{typeof(==),typeof(!=),typeof(!)}}
            return "equal"
        end
        function read_rule(rule::Rule{typeof(<)})
            return rule.compare(1, 2)
        end
        function read_rule(rule::Rule{<:Union{typeof(>),typeof(÷)}})
            return rule.compare(7, 2)
        end
        function run(text::String)
            items = Vector{typeof(-)}(undef, 2)
            texts = String[]
            for verb in Any[<, <=, >, >=, ==, !=, !, nothing]
                push!(texts, name_it(verb, items))
            end
            return string(join_texts(texts, ","), name_it(<, items), name_it(>, 1), name_it(==, 1), name_it(!, 1), read_rule(Rule(<)), read_rule(Rule(>)), read_rule(hide(Rule(÷))),
                          items[1](3, 1), Rule{typeof(*)}(*).compare(3, 4), hide(-) isa Union{typeof(-),typeof(+)}, hide(!) isa typeof(-))
        end
        """,
    "an own method of an operation" => """
        function Base.:(∘)(::typeof(double), other::Int)
            return string("composed with ", other)
        end
        function Base.length(verb::typeof(half))
            return 42
        end
        function run(text::String)
            return string(double ∘ 3, length(half), length(hide(half)))
        end
        """,
    "an own method of `convert`" => """
        struct Action
            verb::Function
            size::Int
        end
        mutable struct Button
            action::Action
            verb::Union{Nothing,typeof(double)}
        end
        function Base.convert(::Type{Action}, ::typeof(double))
            return Action(double, 2)
        end
        function Base.convert(::Type{Action}, verb::Function)
            return Action(verb, 1)
        end
        function Base.convert(::Type{typeof(double)}, value::Int)
            return double
        end
        function change_known()
            button = Button(double, nothing)
            first = button.action.size
            button.action = half
            button.verb = 3
            actions = Action[double, half]
            push!(actions, hide(double))
            push!(actions, hide(half))
            return string(first, button.action.size, button.verb(4), " ", actions[1].size, actions[2].size, actions[3].size, actions[4].size)
        end
        function change_open()
            button = hide(Button(half, double))
            button.action = double
            button.verb = 7
            actions = hide(Action[])
            push!(actions, double)
            verbs = hide(Vector{typeof(double)}(undef, 0))
            push!(verbs, 5)
            return string(button.action.size, button.verb(3), actions[1].size, verbs[1](5))
        end
        function run(text::String)
            written = string(convert(Action, hide(double)).size, convert(typeof(double), 1)(4), convert(typeof(hide(double)), 1)(4), convert(typeof(double), double)(1), convert(Function, double)(3))
            return string(change_known(), " ", change_open(), " ", written)
        end
        """,
    "a constant with a function" => """
        const HELD::typeof(double) = double
        const VERBS = Function[double, half]
        const PAIR = (double, 4)
        function name_it(::typeof(double))
            return "double"
        end
        function name_it(::typeof(half))
            return "half"
        end
        function read_pair(pair::Tuple{typeof(double),Int})
            return pair[1](pair[2])
        end
        function run(text::String)
            return string(HELD(3), name_it(HELD), name_it(VERBS[1]), name_it(VERBS[2]), read_pair(PAIR))
        end
        """]

@testset "`typeof(f)` as $name" for (name, text) in PLACE_TEXTS
    program = FUNCTION_PROGRAM * text
    @test find_errors(ask_about(program)) == []
    for is_direct in (false, true)
        @test find_differences(compile_program(program; is_direct), program, ["run" => "a"]) == []
    end
end

@testset "random methods with the types of functions select as in stock Julia" begin
    differences, counts = compare_function_selections(Xoshiro(1), 50)
    @test differences == []
    @test counts["a call"] > 300 && counts["no winner"] + counts["no winner in the run"] < counts["a call"] ÷ 10
end
