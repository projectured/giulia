# The places where an exact code of a method with type parameters gets a tuple with too few parts or without a part, an operation that has no method for a tuple, and a tuple
# without bytes, such as `()`, from a call whose code only the run knows. Each method runs for tuples of many shapes, and each call is compared with stock Julia: its result, or the
# type of its exception, and what it did before.

load_helpers("LanguageRun", "LanguageText")

const SHORT_TUPLES = TEXT_FUNCTIONS * """
    mutable struct Cell
        value::Int
    end
    struct Money
        cents::Int
    end
    function hide(value)::Any
        return value
    end
    function call(compute)
        return compute()
    end
    function keep(value::T, log::Vector{String}) where {T}
        push!(log, "kept")
        return value
    end
    function describe(exception)
        if exception isa BoundsError
            return string("BoundsError ", exception.a, " ", exception.i)
        elseif exception isa MethodError
            return "MethodError"
        end
        return "another exception"
    end
    """

# What a method does with its tuple `v`. `log` is a list of texts, which the caller prints.
const TUPLE_ACTIONS = [
    "first" => "return v[1]", "second" => "return v[2]", "zero" => "return v[0]", "last" => "return v[end]", "after_last" => "return v[length(v) + 1]",
    "index_of_call" => "return keep(v, log)[2]",
    "two" => "a, b = v\nreturn (b, a)", "three" => "a, b, c = v\nreturn (c, b, a)", "call" => "a, b = keep(v, log)\nreturn (b, a)",
    "given" => "a = 0\nb = 1\ntry\na, b = v\nfinally\npush!(log, string(a, \" \", b))\nend\nreturn a",
    "third_given" => "a = 0\nb = 1\nc = 2\ntry\na, b, c = v\nfinally\npush!(log, string(a, \" \", b, \" \", c))\nend\nreturn a",
    "field" => "cell = Cell(1)\nb = 0\ntry\ncell.value, b = v\nfinally\npush!(log, string(cell.value, \" \", b))\nend\nreturn b",
    "element" => "items = [5, 6]\nb = 0\ntry\nitems[1], b = v\nfinally\npush!(log, string(items[1], \" \", b))\nend\nreturn b",
    "closure" => "a = 0\nread = () -> a\ntry\na, b = v\nfinally\npush!(log, string(call(read)))\nend\nreturn 1",
    "pairs" => "for (a, b) in [v, v]\npush!(log, \"pass\")\nend\nreturn 1", "pairs_of_tuple" => "for (a, b) in (v, v)\npush!(log, \"pass\")\nend\nreturn 1",
    "no_pairs" => "for (a, b) in T[]\npush!(log, \"pass\")\nend\nreturn 1", "pairs_of_call" => "for (a, b) in keep([v], log)\npush!(log, \"pass\")\nend\nreturn 1",
    "loop" => "for x in v\npush!(log, string(x))\nend\nreturn 1", "loop_of_call" => "for x in keep(v, log)\npush!(log, \"pass\")\nend\nreturn 1",
    "loop_result" => "for x in v\nreturn x\nend\nreturn 0", "loop_closure" => "count = 0\nfor x in v\nadd = () -> count + 1\ncount = add()\nend\nreturn count",
    "loop_in_loop" => "for i in 1:3\nfor x in v\ni == 2 && continue\npush!(log, string(i))\nend\nend\nreturn 1",
    "add" => "return v + 1", "add_text" => "return \"a\" + v", "add_twice" => "return v + v", "times" => "return 2 * v", "divide" => "return v ÷ 2", "rest" => "return 7 % v",
    "less" => "return v < 1", "less_text" => "return \"a\" < v", "at_least" => "return v >= Money(1)", "minus" => "return -v", "not" => "return !v",
    "add_open" => "return v + hide(1)", "bits" => "return v & 1", "order" => "return keep(1, log) + keep(v, log)"]
const TUPLE_VALUES = ["()", "(7,)", "(7, 8)", "(7, 8, 9)", "(size = 7,)", "(7, \"a\")"]

# The calls that stop because the language does not have what Julia does there: a variable keeps its type, and a field too.
const LIMITED_CALLS = Dict("given_6" => "b is Int, part 2 of v gives String", "third_given_6" => "b is Int, part 2 of v gives String", "field_6" => "b is Int, part 2 of v gives String",
                           "element_6" => "b is Int, part 2 of v gives String")

make_method(name, body) = "function $name(v::T, log::Vector{String}) where {T}\n$body\nend\n"

# A function that calls a method with one value, and gives what the method did, and its result or its exception.
make_caller(name, call) = """
    function $name(text::String)::String
        log = String[]
        result = ""
        try
            result = string($call)
        catch exception
            result = describe(exception)
        end
        return join_texts([join_texts(log, ","), result], ":")
    end
    """

@testset "an exact code with a tuple that has too few parts" begin
    text, calls = SHORT_TUPLES, Pair{String,String}[]
    for (name, body) in TUPLE_ACTIONS
        text *= make_method("act_$name", body)
        for (index, value) in enumerate(TUPLE_VALUES)
            text *= make_caller("run_$(name)_$index", "act_$name($value, log)")
            push!(calls, "run_$(name)_$index" => "")
        end
    end
    differences = find_differences(text, calls)
    @test Dict(chopprefix(name, "run_") => result.text for ((name, _), _, result) in differences) == LIMITED_CALLS
    # No `catch` takes such a stop, so it has no type of an exception.
    @test all(((_, _, result),) -> result.outcome == Giulia.stopped && result.exception == "ErrorException", differences)
end

@testset "a run that ends with the exception of a short tuple" begin
    text = SHORT_TUPLES * """
        function take_two(value::T) where {T}
            a, b = value
            return a
        end
        function run_two(text::String)
            return string(take_two((1,)))
        end
        function take_pairs(values::Vector{T}) where {T}
            for (a, b) in values
            end
            return "end"
        end
        function run_pairs(text::String)
            return take_pairs([(1,)])
        end
        function get_second(value::T) where {T}
            return value[2]
        end
        function run_second(text::String)
            return string(get_second(()))
        end
        """
    @test find_differences(text, ["run_two" => "", "run_pairs" => "", "run_second" => ""]) == []
end

# The lists behind `...` in a tuple. A number and a character have one element, and a text has its characters.
const SPLAT_VALUES = ["5", "'a'", "'é'", "2.5", "true", "UInt8(3)", "Float32(1.5)", "\"aé€b\"", "\"\"", "[1, 2]", "Any[1, 'b', \"c\"]", "(1, \"a\")", "()", "(size = 7,)"]

@testset "the elements of a number, a character and a text in a tuple" begin
    text, calls = SHORT_TUPLES * """
        function join_exact(value::T) where {T}
            return (0, value..., 1, value...)
        end
        function join_open(value)
            return (hide(2)..., value..., 1, value...)
        end
        function wrap(value)
            return (value...,)
        end
        function run_written(text::String)
            count, letter = ncodeunits(text), 'é'
            return string((count..., letter..., text..., 1.5...), wrap(count) == (count,))
        end
        """, ["run_written" => "", "run_written" => "aé€𝄞"]
    for (index, value) in enumerate(SPLAT_VALUES)
        text *= """
            function run_$index(text::String)
                return string(join_exact($value), " ", join_open(hide($value)), " ", wrap($value), " ", (hide($value)..., 1) isa Tuple{Vararg{Int}})
            end
            """
        push!(calls, "run_$index" => "")
    end
    program = compile_program(text)
    @test find_differences(program, text, calls) == []
    # A search for free memory at each new value finds each value that the tuple needs.
    withenv("GIULIA_SEARCH_EACH" => "1") do
        @test find_differences(program, text, calls) == []
    end
end

# The calls that give a value without bytes in a place of an open type. The run selects the code of the most of them.
const EMPTY_VALUES = SHORT_TUPLES * """
    struct Shown <: Exception
        value::Any
    end
    struct Empty
    end
    struct Box{T}
        value::T
    end
    struct Holder
        action::Function
    end
    struct Joiner
        mark::String
    end
    function (joiner::Joiner)()
        return ()
    end
    function call_open(action)::Any
        return action()
    end
    function call_tuple(action::Function)::Tuple
        return action()
    end
    function call_task(action)::Any
        task = Task(action)
        schedule(task)
        return fetch(task)
    end
    function make_empty()
        return ()
    end
    # Methods with two types of results, and methods that all give an empty tuple.
    function give(value::Int)
        return ()
    end
    function give(value::String)
        return (nothing, ())
    end
    function give(value::Char)
        return (first = nothing,)
    end
    function take(value::Int)
        return ()
    end
    function take(value::String)
        return ()
    end
    """
const EMPTY_CALLS = [
    "call_open(() -> ())" => "()", "call_open(make_empty)" => "()", "call_open(Joiner(\"a\"))" => "()", "call_tuple(() -> ())" => "()", "call_task(() -> ())" => "()",
    "Holder(() -> ()).action()" => "()", "(() -> ())()" => "()", "take(hide(1))" => "()", "give(hide(1))" => "()", "give(hide(\"a\"))" => "(nothing, ())",
    "give(hide('a'))" => "(first = nothing,)", "call_open(() -> ((), ()))" => "((), ())", "call_open(() -> (nothing,))" => "(nothing,)", "call_task(() -> (nothing,))" => "(nothing,)",
    "call_open(() -> (first = nothing,))" => "(first = nothing,)", "call_open(() -> ((), 1))" => "((), 1)", "call_open(() -> Empty())" => "Empty()",
    "call_open(() -> Box(()))" => "Box(())", "call_open(() -> nothing)" => "nothing"]

@testset "a tuple without bytes from a call whose code the run selects" begin
    text, calls = EMPTY_VALUES, Pair{String,String}[]
    for (index, (call, value)) in enumerate(EMPTY_CALLS)
        text *= """
            function run_$index(text::String)
                value = hide($call)
                return string(value === hide($value), value == hide($value), hash(value) == hash($value), value isa Tuple, value isa Tuple{}, $call === $value)
            end
            function show_$index(text::String)
                throw(Shown(($call, hide($call))))
            end
            """
        push!(calls, "run_$index" => "", "show_$index" => "")
    end
    @test [EMPTY_CALLS[parse(Int, last(split(name, "_")))] => result.text for ((name, _), _, result) in find_differences(text, calls)] == []
end
