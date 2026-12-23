# Own methods of the functions and operators of the language, such as `==(Color, Color)`, in the store: what an edit of them compiles, which tests it
# runs again, and how each command names them. The server in the language and the server in Julia give the same answers.

load_helpers("EditCost", "Example", "NamedProgram", "NewServerUse", "ServerUse")

const OPERATION_PROGRAM = """
    struct Color
        red::Int
        blue::Int
    end

    struct Order
        color::Color
    end

    struct Stack
        items::Vector{Int}
    end

    function make_color(red::Int)
        return Color(red, 1)
    end

    function test_same()
        return make_color(1) == Color(1, 1)
    end

    function test_red()
        return make_color(3).red == 3
    end

    function test_number()
        return 1 + 1 == 2
    end

    function test_other()
        return [make_color(1)] != [make_color(2)]
    end
    """

"How many functions an edit compiled and how many tests it ran."
find_edit_counts(answer) = Tuple(parse.(Int, match(r"\"compiled_count\": (\d+), \"ran_count\": (\d+)", answer).captures))

@testset "own operations in the store" begin
    @testset "an edit of an own operation runs only the tests that use it" begin
        with_both_servers() do ask
            set(input) = ask("set"; input)
            @test contains(set(OPERATION_PROGRAM), "\"passed\": 4")
            # No test uses the length of a `Stack`, and the length of an array stays the one of the language.
            @test find_edit_counts(set("function Base.length(stack::Stack)\n    return length(stack.items)\nend")) == (0, 0)
            # The first own `==` of two colors is the one of `test_same`, and `!=` of two arrays in `test_other` calls it too.
            answer = set("function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red\nend")
            @test contains(answer, "\"passed\": 4") && find_edit_counts(answer) == (3, 2)
            answer = set("function Base.:(==)(a::Color, b::Color)\n    return a.blue == b.blue\nend")
            @test contains(answer, "\"test\": \"test_other()\", \"outcome\": \"failed\"") && last(find_edit_counts(answer)) == 2
            # A test through the fallback of `<` reads the own `isless`.
            answer = set("function Base.isless(a::Color, b::Color)\n    return a.red < b.red\nend\nfunction test_before()\n    return make_color(1) < make_color(2)\nend")
            @test last(find_edit_counts(answer)) == 1
            @test last(find_edit_counts(set("function Base.isless(a::Color, b::Color)\n    return a.red > b.red\nend"))) == 1
        end
    end

    @testset "an error in an own operation blocks its callers, and names its definition" begin
        with_both_servers() do ask
            ask("set"; input = OPERATION_PROGRAM)
            answer = ask("set"; input = "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.green\nend")
            @test contains(answer, "\"blocked\": [{\"test\": \"test_other()\", \"error_in\": \"==(Color, Color)\"}, {\"test\": \"test_same()\", \"error_in\": \"==(Color, Color)\"}]")
            @test contains(ask("set"; input = "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red\nend"), "\"passed\": 4")
            # The error of a method that the program does not have is in the caller.
            ask("set"; input = "function Base.isless(a::Color, b::Color)\n    return a.red < b.red\nend\nfunction is_first(a::Color, b::Color)\n    return a < b || a >= b\nend\nfunction test_first()\n    return is_first(make_color(1), make_color(2))\nend")
            @test contains(ask("delete", "isless"), "\"test\": \"test_first()\", \"error_in\": \"is_first(Color, Color)\"")
            @test contains(ask("show", "is_first"), "isless(Color, Color)")
        end
    end

    @testset "each command names an own operation" begin
        with_both_servers() do ask
            ask("set"; input = OPERATION_PROGRAM * """
                function Base.:(==)(a::Color, b::Color)
                    return a.red == b.red
                end
                function Base.length(stack::Stack)
                    return length(stack.items)
                end
                function Base.length(order::Order)
                    return 1
                end
                """)
            @test contains(ask("show", "==(Color, Color)"), "function Base.:(==)(a::Color, b::Color)")
            @test contains(ask("show", "=="), "function Base.:(==)(a::Color, b::Color)")
            # A function of the language is no thing of the program, so its name means its methods, and an answer about one thing lists them.
            @test contains(ask("show", "length"), "more than one thing has the name length: length(Order), length(Stack)\"")
            @test contains(ask("move", "length", "stack.gl"), "length(Order), length(Stack); write its types too\"")
            uses = ask("uses", "==(Color, Color)")
            @test contains(uses, "test_same()") && contains(uses, "test_other()") && !contains(uses, "test_red()")
            foreach(words -> ask(words...), (["show"], ["list"], ["move", "length(Stack)", "stack.gl"], ["show", "stack.gl"], ["delete", "length(Order)"]))
            @test count("function Base.length(", ask("show", "length")) == 1
            # A new name of the struct is the new name in its methods.
            ask("rename", "Color", "Paint")
            @test contains(ask("show", "==(Paint, Paint)"), "function Base.:(==)(a::Paint, b::Paint)")
            ask("delete", "==(Paint, Paint)")
            @test contains(ask("test"), "\"passed\": 4")
            # A function that waits for another one with an error asks for no other result type, but its call is a use.
            ask("set"; input = "function get_wrong()\n    return missing_name\nend\nfunction count_items(stack::Stack)\n    first = get_wrong()\n    return length(stack)\nend")
            @test contains(ask("uses", "length(Stack)"), "count_items(Stack)")
            @test contains(ask("show", "length(Stack)"), "\"callers\": [\"count_items(Stack)\"]")
            ask("delete", "count_items", "get_wrong")
            # A function that calls itself is one of its callers.
            ask("set"; input = "function count_down(x::Int)::Int\n    if x == 0\n        return 0\n    end\n    return count_down(x - 1)\nend")
            @test contains(ask("show", "count_down"), "\"callers\": [\"count_down(Int)\"]")
            # An operation of the language has no definition that an edit can change.
            ask("delete", "+")
            ask("rename", "length", "size")
        end
    end

    @testset "a method of the call of a struct" begin
        with_both_servers() do ask
            set(input) = ask("set"; input)
            @test contains(set("""
                struct AtLeast
                    bound::Int
                end
                struct Shift
                    distance::Int
                end
                function count_values(test, values::Vector{Int})
                    count = 0
                    for value in values
                        if test(value)::Bool
                            count = count + 1
                        end
                    end
                    return count
                end
                function test_closure()
                    return count_values(value::Int -> value == 1, [1, 2]) == 1
                end
                function test_other()
                    return Shift(1).distance == 1
                end
                """), "\"passed\": 2")
            answer = set("function (limit::AtLeast)(value::Int)\n    return value >= limit.bound\nend\nfunction test_known()\n    return AtLeast(2)(2)\nend\n" *
                         "function test_open()\n    return count_values(AtLeast(2), [1, 2, 3]) == 2\nend")
            @test contains(answer, "\"passed\": 4")
            # Only the tests that ran the method run again.
            answer = set("function (limit::AtLeast)(value::Int)\n    return value > limit.bound\nend")
            @test find_edit_counts(answer)[2] == 2 && contains(answer, "\"test\": \"test_known()\", \"outcome\": \"failed\"")
            @test contains(ask("explain", "test_known"), "AtLeast(2)(2)")
            # The method of another struct is not a part of the programs of these tests.
            @test last(find_edit_counts(set("function (shift::Shift)(value::Int, more::String = \"a, b\")\n    return value + shift.distance\nend"))) == 0
            @test contains(ask("show", "(::AtLeast)(Int)"), "function (limit::AtLeast)(value::Int)\\n    return value > limit.bound\\nend")
            uses = ask("uses", "(::AtLeast)(Int)")
            @test contains(uses, "test_known()") && !contains(uses, "test_other()")
            @test contains(ask("uses", "AtLeast"), "(::AtLeast)(Int)")
            # The method stands beside its struct, and a new name of the struct is the new name in the method.
            ask("move", "Shift", "shift.gl")
            set("function (shift::Shift)()\n    return shift.distance\nend")
            @test contains(ask("show", "shift.gl"), "function (shift::Shift)()")
            ask("rename", "AtLeast", "Limit")
            @test contains(ask("show", "(::Limit)(Int)"), "function (limit::Limit)(value::Int)")
            answer = set("function f(limit::Limit)\n    return limit(\"a\")\nend")
            @test contains(answer, "there is no (::Limit)(String); the methods for this value are (::Limit)(Int)")
            ask("delete", "f")
            ask("delete", "(::Limit)(Int)")
            @test contains(ask("show", "test_known"), "a call needs a function, Limit gives Limit")
            ask("undo")
            ask("test")
        end
    end

    # These are the first two rows of section 7 of `plan/pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md`.
    @testset "an edit of a method of the call of a struct checks, compiles and runs only what it reaches" begin
        folder = mktempdir()
        with_new_server(folder) do send
            make_struct(index) = """
                struct Limit$index
                    bound::Int
                end
                function test_limit_$index()
                    return calls(Limit$index($index), 5)
                end
                """
            method(index, sign) = "function (limit::Limit$index)(value::Int)\n    return value $sign limit.bound\nend\n"
            program = "function calls(test, value::Int)\n    return test(value)::Bool\nend\nfunction test_known()\n    return Limit1(1)(5)\nend\n" * join(make_struct(index) for index in 1:5)
            measure(text) = last(measure_edit(() -> send("set", "main"; input = text), folder))
            send("set", "main"; input = program * join(method(index, ">=") for index in 1:4))
            cost = measure(method(1, ">"))
            # `test_known` has a copy of the small method.
            @test [cost.checked, cost.compiled, cost.ran] == [["::(Limit1, Int)"], ["::(Limit1, Int)", "called ::(Limit1, Any)", "test_known()"], ["test_known()", "test_limit_1()"]]
            # The first method makes the struct a function: it gets an entry and a new description, and no other struct does.
            cost = measure(method(5, ">="))
            @test [cost.checked, cost.compiled, cost.ran] == [["::(Limit5, Int)"], ["::(Limit5, Int)", "called ::(Limit5, Any)", "type Limit5"], ["test_limit_5()"]]
        end
    end

    @testset "the report of a fault goes through a function that the language or a default value makes" begin
        with_both_servers() do ask
            ask("set"; input = """
                struct Color
                    red::Int
                end
                function Base.:(==)(a::Color, b::Color)
                    return a.red == b.red
                end
                function Base.isless(a::Color, b::Color)
                    return a.red < b.red
                end
                function test_different()
                    return !([Color(1)] != [Color(1)])
                end
                function test_order()
                    return Color(1) <= Color(2)
                end
                function scale(x::Int, factor::Int = 2)
                    return x * factor
                end
                function test_scale()
                    return scale(4) == 8
                end
                """)
            # Such a function has no text, so its call has its name and its arguments, and no expression.
            ask("set"; input = "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red + 1\nend")
            answer = ask("explain", "test_different")
            @test contains(answer, "{\"call\": \"==(Color(1), Color(1))\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\"")
            @test contains(answer, "{\"call\": \"==([Color(1)], [Color(1)])\", \"expression\": null}, {\"call\": \"!=([Color(1)], [Color(1)])\", \"expression\": null}, ")
            @test contains(answer, "{\"call\": \"test_different()\", \"expression\": \"[Color(1)] != [Color(1)]\"}")
            ask("set"; input = "function Base.isless(a::Color, b::Color)\n    return div(a.red, b.red - 2) == 0\nend")
            answer = ask("explain", "test_order")
            @test contains(answer, "{\"call\": \"<=(Color(1), Color(2))\", \"expression\": null}") && contains(answer, "\"expression\": \"div(a.red, b.red - 2)\"")
            ask("set"; input = "function scale(x::Int, factor::Int = 2)\n    return x + factor\nend")
            answer = ask("explain", "test_scale")
            @test contains(answer, "{\"call\": \"scale(4, 2)\", \"place\": \"result\", \"before\": \"8\", \"now\": \"6\"")
            @test contains(answer, "[{\"call\": \"scale(4)\", \"expression\": null}, {\"call\": \"test_scale()\", \"expression\": \"scale(4)\"}]")
        end
    end
end
