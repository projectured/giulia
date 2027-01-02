# Calls with a list, `f(items...)` and `draw(text; options...)`, in the store: the programs that a server takes, the errors of an edit, and the edits of a function that such a call
# uses. A program from a text without a store does not reach the code that finds the uses and the errors of an edit. Both servers give the same answers.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const LIST_PROGRAM = """
    function pair(first, second)
        return first * 10 + second
    end

    function draw(text::String; size::Int = 12)
        return string(text, size)
    end
    """

"The answer of an edit that gives the branch `main` this program and one text more."
set_program(ask, text) = ask("set", "main.gl", "--whole", "--all"; input = LIST_PROGRAM * "\n" * text)

# Each program has one test, which passes.
const VALUE_CALLS = [
    "function call(f, items::Tuple{Int,Int})\n    return f(items...)\nend\n\nfunction test_call()\n    return call(pair, (1, 2)) == 12\nend\n",
    "function call(f)\n    return f((1, 2)...)\nend\n\nfunction test_call()\n    return call(pair) == 12\nend\n",
    "function test_call()\n    add = (a, b) -> a * 10 + b\n    return add((1, 2)...) == 12\nend\n",
    "function call(items::Vector{Int}, options::NamedTuple)\n    return string(pair(items...), draw(\"a\"; options...))\nend\n\nfunction test_call()\n    return call([1, 2], (size = 3,)) == \"12a3\"\nend\n",
    # A call for which the code throws a `MethodError` needs no code of a method that fits it. The next program removes `own(String)`, whose code of default values does not
    # call it, and keeps its caller `test_call()`.
    "function own(x::Int, others...; size = 1)\n    return size + length(others)\nend\n\nfunction own(text::String = \"a\")\n    return 0\nend\n\n" *
    "function test_call()\n    return own([1, 2]...; size = 7) == 8\nend\n",
    "function own(x::Int, others...; size = 1)\n    return size + length(others)\nend\n\nfunction own(texts::String...)\n    return 0\nend\n\n" *
    "function test_call()\n    return own([1, 2]...; size = 7) == 8\nend\n",
    "struct Crate{T}\n    value::T\n    count::Int\nend\n\nfunction Crate{T}(items...; more::T = 1) where {T}\n    return Crate(more, length(items) + 10)\nend\n\n" *
    "function get_open(value)::Any\n    return value\nend\n\nfunction test_call()\n    return Crate{Int}(get_open(1)).count == 11\nend\n"]

# The method `show_it` with a wrong call, and the message of the edit.
const WRONG_CALLS = [
    "draw(\"a\"; (width = 5,)...)" => "draw(String) has no keyword width",
    "draw(\"a\"; (size = \"b\",)...)" => "the keyword size of draw(String) needs Int, the call gives String",
    "draw(1; options...)" => "there is no draw(Int); draw exists as draw(String)",
    "pair((1,)...)" => "there is no pair(Int); pair exists as pair(Any, Any)",
    "no_such(items...)" => "there is no function or struct no_such",
    "no_such(1, items...)" => "there is no function or struct no_such",
    "no_such((1, 2)...)" => "there is no function or struct no_such",
    "no_such(items...; width = 1)" => "there is no function or struct no_such",
    "no_such(1; options...)" => "there is no function or struct no_such",
    "no_such(; (width = 1,)...)" => "there is no function or struct no_such",
    "no_such(items...; options...)" => "there is no function or struct no_such"]

# A closure with keywords, and its calls in two other functions: one knows it, and for the other one only the run does.
const KEYWORD_CLOSURE_TEXT = """
    function make_draw(kept::Int)
        return (x::Int; size::Int = kept, scale::Int = 1) -> x * 100 + size * 10 + scale
    end

    function call_known()
        return make_draw(3)(1; scale = 2)
    end

    function call_open(draws::Vector{Any})
        return draws[1](1; scale = 2)
    end

    function test_known()
        return call_known() == 132
    end

    function test_open()
        return call_open(Any[make_draw(3)]) == 132 && call_open(Any[(x; scale, rest...) -> x + scale]) == 3
    end
    """

# A closure with an argument that takes each other value, and its calls in two other functions, as above.
const LIST_CLOSURE_TEXT = """
    function make_join(kept::Int)
        return (first::Int, others::Int...) -> first + kept * length(others)
    end

    function call_known()
        return make_join(10)(1, 2, 3)
    end

    function call_open(joins::Vector{Any})
        return joins[1](1, 2, 3)
    end

    function test_known()
        return call_known() == 21
    end

    function test_open()
        return call_open(Any[make_join(10)]) == 21
    end
    """

# `map(f, size)` of a tuple with names whose type only the run knows. The language has this method for the function with the name `map`, also when no method of the program takes two values.
const MAP_TEXT = """
    function map(change, items::Tuple)
        return change(items[1])
    end

    function add_one(number)
        return number + 1
    end

    function get_open(value)::Any
        return value
    end

    function test_names()
        return map(add_one, get_open((width = 1, height = 2))) === (width = 2, height = 3)
    end

    function test_list()
        items = Any[add_one, (width = 1, height = 2)]
        return map(items...) === (width = 2, height = 3)
    end

    function test_plain()
        return map(add_one, get_open((1, 2))) == 2
    end
    """

# A method with a type parameter that a call with a list names in braces.
const MAKE_CRATE = """
    function make_crate(value::T, others...) where {T}
        return Crate{T}(value, others...)
    end
    """

# The same, also in a condition.
const MAKE_SLIP = """
    function make_slip(value::T, others::Int...) where {T}
        requires(Slip{T}(value, others...).size > 0)
        return Slip{T}(value, others...)
    end
    """

const CRATE_TEXT = """
    struct Crate{T}
        value::T
        count::Int
    end

    struct Slip{T}
        value::T
        size::Int
    end

    function get_open(value)::Any
        return value
    end

    function Crate{Int}(items...)
        return Crate(0, length(items))
    end

    function make_text(items::Vector{Int})
        return Crate{String}(items...)
    end

    """ * MAKE_CRATE * "\n" * MAKE_SLIP * """

    function throws_method_error(items::Vector{Int})
        try
            make_text(items)
        catch exception
            return exception isa MethodError
        end
        return false
    end

    function test_written_type()
        return Crate{Int}(get_open((1, 2, 3))...).count == 3 && Crate{Int}([1, 2, 3]...).value == 0
    end

    function test_other_type()
        return throws_method_error([1, 2, 3])
    end

    function test_type_parameter()
        return make_crate("a", 2).value == "a" && make_slip("b", 3).size == 3
    end
    """

# The same, where no method of the program takes two values.
const LONG_MAP_TEXT = replace(MAP_TEXT, "map(change, items::Tuple)" => "map(change, items::Tuple, rest)", "map(add_one, get_open((1, 2)))" => "map(add_one, (1, 2), 3)")

"The outcome and the text of each test in an answer that did not pass."
read_problems(answer) = [String(match[1]) => (String(match[2]), String(match[3])) for match in
                         eachmatch(r"\{\"test\": \"([^\"]*)\", \"outcome\": \"([^\"]*)\", (?:\"exception\": \"[^\"]*\", )?\"reason\": \"([^\"]*)\"", answer)]

"The slots and the messages of the errors in an answer."
read_errors(answer) = [String(match[1]) => replace(match[2], "\\\"" => "\"") for match in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"((?:[^\"\\]|\\.)*)\"", answer)]

@testset "calls with a list in the store" begin
    with_both_servers() do ask
        @testset "a call of a value with a list" begin
            for text in VALUE_CALLS
                answer = set_program(ask, text)
                @test read_errors(answer) == [] && contains(answer, "\"passed\": 1")
            end
        end

        @testset "an edit of a closure with keywords reaches the calls of the closure" begin
            is_right(answer) = read_errors(answer) == [] && read_problems(answer) == []
            @test is_right(set_program(ask, KEYWORD_CLOSURE_TEXT))
            @test is_right(set_program(ask, replace(KEYWORD_CLOSURE_TEXT, "= kept," => "= kept + 1,", "132" => "142")))
            edits = [("size::Int = kept", "size::Int", "needs the keyword size"),
                     ("scale::Int = 1) ->", "scale::Float64 = 1.0) ->", "needs Float64, the call gives Int"),
                     (", scale::Int = 1) -> x * 100 + size * 10 + scale", ") -> x * 100 + size * 10 + 2", "has no keyword scale")]
            for (before, after, message) in edits
                answer = set_program(ask, replace(KEYWORD_CLOSURE_TEXT, before => after))
                @test any(((slot, text),) -> slot == "call_known()" && contains(text, message), read_errors(answer))
            end
            @test is_right(set_program(ask, KEYWORD_CLOSURE_TEXT))
        end

        @testset "an edit of a closure that takes any number of values reaches the calls of the closure" begin
            is_right(answer) = read_errors(answer) == [] && read_problems(answer) == []
            @test is_right(set_program(ask, LIST_CLOSURE_TEXT))
            @test is_right(set_program(ask, replace(LIST_CLOSURE_TEXT, "length(others)" => "length(others) + 1", "21" => "22")))
            edits = [("others::Int...", "others::String...", "is String, the value gives Int"), ("others::Int...", "second::Int, third::Int, fourth::Int, others::Int...", "takes 4 or more values, the call gives 3")]
            for (before, after, message) in edits
                answer = set_program(ask, replace(LIST_CLOSURE_TEXT, before => after))
                @test any(((slot, text),) -> slot == "call_known()" && contains(text, message), read_errors(answer))
            end
            @test is_right(set_program(ask, LIST_CLOSURE_TEXT))
        end

        @testset "an error of a call with a list has its message" begin
            for (call, message) in WRONG_CALLS
                answer = set_program(ask, "function show_it(items::Vector{Int}, options::NamedTuple)\n    return $call\nend\n")
                @test (call, read_errors(answer)) == (call, ["show_it(Vector{Int}, NamedTuple)" => message])
            end
            answer = set_program(ask, "function count_down(number::Int; options...)\n    if number == 0\n        return 0\n    end\n    return count_down(number - 1; options...)\nend\n")
            @test first.(read_errors(answer)) == ["count_down(Int)"] && contains(answer, "written result type")
        end

        @testset "a call with a list of a type in braces calls only the constructor of this type" begin
            answer = set_program(ask, CRATE_TEXT)
            @test read_errors(answer) == []
            @test read_problems(ask("test", "--all")) == []
            # The uses of the type, also those in a call with a list, and the callers of the constructor.
            uses = ask("uses", "Crate")
            @test all(name -> contains(uses, "\"slot\": \"$name\""), ("test_written_type()", "make_text(Vector{Int})", "make_crate(Any, Vararg{Any})"))
            @test contains(ask("show", "Crate{Int}(Vararg{Any})"), "\"callers\": [\"test_written_type()\"]")
            # Another name of the type parameter.
            answer = ask("set"; input = replace(MAKE_CRATE * "\n" * MAKE_SLIP, "T" => "S"))
            @test read_errors(answer) == [] && read_problems(ask("test", "--all")) == []
            # Without the constructor, the call has no method for three values.
            answer = ask("delete", "Crate{Int}(Vararg{Any})", "--all")
            @test read_errors(answer) == [] && first.(read_problems(ask("test", "--all"))) == ["test_written_type()"]
        end

        @testset "an edit deletes the function of a call with a list" begin
            answer = set_program(ask, "function show_it(items::Vector{Int}, options::NamedTuple)\n    return string(pair(items...), draw(\"a\"; options...))\nend\n")
            @test read_errors(answer) == []
            @test read_errors(ask("delete", "pair(Any, Any)", "--all")) == ["show_it(Vector{Int}, NamedTuple)" => "pair has no method"]
        end

        # `with_both_servers` compares each answer, so both servers name the same callers.
        @testset "the callers of a method with default values" begin
            find_callers(slot, answer) = [String(match[1]) for match in eachmatch(Regex("\"slot\": \"\\Q$slot\\E\"[^}]*\\}[^}]*\"callers\": \\[([^\\]]*)\\]"), answer)]
            answer = set_program(ask, "function wrap(text::String = \"a\")\n    return 0\nend\n\nfunction wrap_all(items)\n    return wrap(items...; size = 7)\nend\n")
            @test read_errors(answer) == ["wrap_all(Any)" => "wrap() has no keyword size"]
            # `wrap()` selects a method for `"a"`, which is not in the text of `wrap(String)`.
            @test find_callers("wrap(Any, Any)", ask("set"; input = "function wrap(x, y = 3; size = 4)\n    return size\nend\n")) == [""]
            # The code before the body of the method called the body.
            @test find_callers("wrap(Any, Any)", ask("set"; input = "function wrap(x, y = 3)\n    return \"b\"\nend\n")) == [""]
        end

        # After another name of the function, no method takes the tuple, and the tests run again. In the long text, no method of the new name takes two
        # arguments, so the call in `test_names()` is an error of the text.
        @testset "map of a tuple with names whose type only the run knows" begin
            no_method = ["test_names()" => "there is no change_first(typeof(add_one), Any); change_first exists as change_first(Any, Tuple, Any)"]
            for (text, errors, stopped) in ((MAP_TEXT, [], ["test_list()", "test_names()"]), (LONG_MAP_TEXT, no_method, ["test_list()"]))
                @test read_errors(set_program(ask, text)) == []
                @test read_problems(ask("test", "--all")) == []
                @test read_errors(ask("rename", "map", "change_first", "--all")) == errors
                answer = ask("test", "--all")
                @test [slot for (slot, (outcome, reason)) in sort(read_problems(answer)) if outcome == "stopped" && startswith(reason, "no method fits the call change_first(")] == stopped
                @test contains(answer, "\"blocked\": [{\"test\": \"test_names()\"") == !isempty(errors)
                ask("rename", "change_first", "map", "--all")
                @test read_problems(ask("test", "--all")) == []
            end
        end
    end
end
