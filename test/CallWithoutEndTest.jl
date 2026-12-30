# The calls that never come back to their caller, because each path of the called methods throws or never ends. The program can use such a call as a value, as in Julia.

load_helpers("CallComparison", "LanguageText")

const FAILING_FUNCTIONS = """
    abstract type Shape end
    struct Dot <: Shape
        size::Int
    end
    struct Line <: Shape
        size::Int
    end
    struct Ring <: Shape
        size::Int
    end
    function hide(value::Any)::Any
        return value
    end
    function fail(text::String)
        throw(ArgumentError(text))
    end
    fail_short(text::String) = error(text)
    function fail_twice(count::Int)
        if count > 3
            error("many")
        else
            throw(ArgumentError("few"))
        end
    end
    function fail_with_defaults(text::String = "a"; mark::String = "!")
        error(string(text, mark))
    end
    function fail_for_each(value::T) where {T}
        error("no value")
    end
    function refuse(shape::Dot)
        shape isa Dot && throw(ArgumentError("no dot"))
        return shape.size
    end
    function refuse(shape::Line)
        throw(ArgumentError("no line"))
    end
    function measure(shape::Dot)
        return shape.size
    end
    function measure(shape::Shape)
        error("no size")
    end
    function check(count::Int)
        count > 3 && error("many")
        return count
    end
    """
"The text of an exception, or that of the value."
const CATCH_CALL = """
    function catch_call(call::Function)
        try
            return string(call())
        catch exception
            return exception isa ArgumentError ? string("argument: ", exception.msg) : exception isa ErrorException ? string("error: ", exception.msg) : exception isa MethodError ? "no method" : "another"
        end
    end
    """

@testset "a call that never comes back can stand in each place of a value" begin
    failing = ["fail(\"a\")", "fail_short(\"a\")", "fail_twice(length(values))", "fail_with_defaults()", "fail_with_defaults(\"b\"; mark = \"?\")", "fail_for_each(1)", "refuse(Dot(1))", "refuse(Line(1))", "refuse(shape)", "refuse(hide(Line(1)))"]
    uses = ["first = length(values) == 0 ? CALL : values[1]\n return first", "return length(values) == 0 ? CALL : values[1]", "first = if length(values) == 0\n CALL\n else\n values[1]\n end\n return first",
            "is_right = length(values) > 0 && values[1] > 3 || CALL\n return is_right", "is_right = length(values) > 0 && CALL\n return is_right", "return string(length(values), CALL)", "sizes = Int[]\n length(values) > 0 || push!(sizes, CALL)\n return length(sizes)",
            "value = CALL\n return value", "return CALL", "return [CALL, 1]", "CALL\n return 1", "try\n return CALL\n catch\n return 4\n end", "values[1] = length(values) > 1 ? 7 : CALL\n return values[1]"]
    pairs = [(call, use) for call in failing for use in uses]
    definitions = join("function use_$index(values::Vector{Int}, shape::Shape)\n $(replace(use, "CALL" => call))\nend\n" for (index, (call, use)) in enumerate(pairs))
    calls = ["catch_call(() -> use_$index($values, $shape))" for index in eachindex(pairs) for (values, shape) in (("Int[]", "Dot(1)"), ("[5, 6]", "Line(2)"))]
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions, calls) == []
end

@testset "a closure that only throws can stand in the place of a value" begin
    uses = ["size = count > 3 ? count : stop(1)\n return size", "return stop(count)", "stop(count)\n return count", "return run_call(stop, count)", "return count > 3 || stop(count)", "return string(count, stop(count))"]
    closures = ["stop = function (value::Int)\n error(\"stop\")\n end", "stop = value -> error(\"stop\")", "function stop(value::Int)\n value > 100 ? error(\"large\") : error(\"small\")\n end", "stop = fail_for_each"]
    definitions = """
        function run_call(call::Function, value::Int)
            return call(value)
        end
        function run_exact(call::F, value::V) where {F,V}
            return call(value)
        end
        """
    pairs = [(closure, use) for closure in closures for use in uses]
    functions = join("function use_$index(count::Int)\n $closure\n $use\nend\n" for (index, (closure, use)) in enumerate(pairs))
    calls = ["catch_call(() -> use_$index($count))" for index in eachindex(pairs) for count in (1, 5)]
    push!(calls, "catch_call(() -> run_exact(fail_for_each, 1))", "catch_call(() -> run_exact(fail_short, \"a\"))", "catch_call(() -> run_call(fail_for_each, 1))")
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions * functions, calls) == []
end

@testset "a method that never comes back adds nothing to the result of a call" begin
    definitions = """
        function use(shape::Shape)
            size = measure(shape)
            return size + 1
        end
        function use(shape::Any)
            return measure(shape)
        end
        function use_checked(count::Int)
            size = check(count)
            return size + 1
        end
        """
    calls = ["catch_call(() -> $call)" for call in ("use(Dot(2))", "use(Line(2))", "use(hide(Dot(2)))", "use(hide(Ring(2)))", "use(hide(\"a\"))", "use_checked(2)", "use_checked(5)", "refuse(hide(Ring(1)))")]
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions, calls) == []
end

@testset "a method of default values ends as the method that it selects" begin
    definitions = """
        function pick(count::Int, other::Any = 1)
            error("no")
        end
        function pick(count::Int, other::Int)
            return count + other
        end
        function keep(count::Int, other::Any = 1; size::Int = 2)
            return count
        end
        function keep(count::Int, other::Int; size::Int = 3)
            error("other")
        end
        """
    calls = ["catch_call(() -> $call)" for call in ("pick(1)", "pick(1) + 1", "pick(1, \"a\")", "keep(1)", "keep(1; size = 4)", "keep(1, \"a\"; size = 4) + 1", "string(keep(1; size = 4), pick(1))")]
    @test find_call_differences(FAILING_FUNCTIONS * CATCH_CALL * definitions, calls) == []
    # The selected method can come back without a value, although the method with the default value never comes back.
    text = "function pick(count::Int, other::Any = 1)\n error(\"no\")\nend\nfunction pick(count::Int, other::Int)\n count > 3 && error(\"large\")\nend\nfunction use()\n return pick(1)\nend"
    @test last.(find_errors(ask_about(text))) == ["default pick(Int) gives no value; a block of lines gives a value only with `return`"]
end

@testset "a function that can come back without a value gives none" begin
    message = "gives no value; a block of lines gives a value only with `return`"
    find_messages(definition) = unique(last.(find_errors(ask_about(FAILING_FUNCTIONS * definition))))
    # A call in a line of its own ends no path of the function around it.
    @test find_messages("function pass()\n fail(\"a\")\nend\nfunction use()\n return pass()\nend") == ["pass() $message"]
    @test find_messages("function stop(count::Int)\n count > 3 && error(\"many\")\nend\nfunction use()\n return stop(1)\nend") == ["stop(Int) $message"]
    @test find_messages("function stop(count::Int)\n if count > 3\n error(\"many\")\n end\n return\nend\nfunction use()\n return stop(1)\nend") == ["stop(Int) $message"]
    open_message = "gives no value; a method that can fit has no `return` with a value"
    @test find_messages("function refuse(shape::Ring)\n shape.size > 3 && error(\"large\")\nend\nfunction use(shape::Shape)\n return refuse(shape)\nend") == ["refuse(Shape) $open_message"]
end

@testset "an edit lets a function come back" begin
    text = "function fail(count::Int)\n error(\"no\")\nend\nfunction use(count::Int)\n return count > 3 ? count : fail(count)\nend"
    @test find_errors(ask_about(text)) == []
    changed = replace(text, "error(\"no\")" => "count > 5 && error(\"no\")")
    @test last.(find_errors(ask_about(changed))) == ["fail(Int) gives no value; a block of lines gives a value only with `return`"]
end
