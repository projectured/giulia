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

    @testset "an edit of a method for values of the language runs only the tests whose calls it takes" begin
        program = """
            function compare_open(a::Any, b::Any)::Bool
                return a < b
            end
            function read_open(items::Any, places::Any)
                return items[places]
            end
            function test_tuples()
                return compare_open((1, "a"), (2, "a"))
            end
            function test_texts()
                return compare_open("a", "b")
            end
            function test_numbers()
                return compare_open(1, 2)
            end
            function test_known()
                return isless((1, "a"), (2, "a"))
            end
            function test_places()
                return length(read_open([1, 2], [1])) == 1
            end
            function test_place()
                return read_open([1, 2], 1) == 1
            end
            """
        # The input of each edit, with the count of the tests that pass, and the counts of `find_edit_counts`. Each edit runs one test: the one whose call takes the method. The result of a test that
        # ended because the language lacks an operation stays until then.
        edits = [("isless(a::Tuple, b::Tuple)\n    return length(a) == 2", 3, (2, 1)), (":<(a::Tuple, b::Tuple)\n    return length(a) == 2", 4, (5, 1)),
                 (":<(a::Tuple, b::Tuple)\n    return length(a) == 3", 3, (2, 1)), ("isless(a::String, b::String)\n    return ncodeunits(a) == 1", 4, (3, 1)),
                 ("isless(a::String, b::String)\n    return ncodeunits(a) == 2", 3, (2, 1)), ("getindex(items::Vector{Int}, places::Vector{Int})\n    return [items[places[1]]]", 4, (3, 1)),
                 ("getindex(items::Vector{Int}, places::Vector{Int})\n    return Int[]", 3, (2, 1))]
        with_both_servers() do ask
            is_missing(answer) = contains(answer, "\"slot\": \"test_known()\", \"line\": 2, \"message\": \"`isless` needs two numbers or two characters")
            answer = ask("set", "--all"; input = program)
            @test is_missing(answer) && contains(answer, "\"passed\": 2,") && count("Giulia has no", answer) == 3
            for (method, passed_count, edit_counts) in edits
                answer = ask("set", "--all"; input = "function Base.$method\nend")
                @test (method, contains(answer, "\"errors\": []"), contains(answer, "\"passed\": $passed_count,"), find_edit_counts(answer)) == (method, true, true, edit_counts)
            end
            # The language computes a call that this method takes too.
            @test contains(ask("set", "--all"; input = "function Base.isless(a::Union{Tuple,Real}, b::Union{Tuple,Real})\n    return true\nend"), "keeps its meaning")
            # Without the methods, each call has its first answer again.
            foreach(method -> ask("delete", method, "--all"), ("getindex(Vector{Int}, Vector{Int})", "isless(String, String)", "<(Tuple, Tuple)"))
            answer = ask("delete", "isless(Tuple, Tuple)", "--all")
            @test is_missing(answer) && contains(answer, "\"passed\": 2,") && count("Giulia has no", answer) == 3
        end
    end

    @testset "an edit of a comparison with one value runs only the tests that call the method" begin
        make_test(body, type) = "function Base.:(==)(value$type)\n    return Waiting($body)\nend\n"
        make_opposite(body) = "function Base.:!(test::Function)\n    return Opposite($body, test)\nend\n"
        program = """
            struct Waiting <: Function
                x::Any
            end
            function (waiting::Waiting)(value)
                return value == waiting.x
            end
            struct Opposite <: Function
                sign::Bool
                test::Function
            end
            function (opposite::Opposite)(value)
                return opposite.test(value)::Bool == opposite.sign
            end
            function call_with(f, value)
                return f(value)
            end
            function test_number()
                return (==(2))(1 + 1)::Bool
            end
            function test_text()
                return (==("a"))("a")::Bool
            end
            function test_open()
                return call_with(call_with(==, 3), 3)::Bool
            end
            function test_opposite()
                return (!isodd_number)(2)::Bool
            end
            function isodd_number(x::Int)
                return rem(x, 2) == 1
            end
            function test_two()
                return 1 + 1 == 2 && !(1 == 2)
            end
            """
        with_both_servers() do ask
            find_failed(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"outcome\": \"failed\"", answer))
            set(input) = ask("set"; input)
            # Without the methods, a call with a known count is an error, and a call of a value throws in the run.
            answer = set(program)
            @test contains(answer, "there is no method ==(Int); the language compares two values")
            @test contains(answer, "there is no method !(typeof(isodd_number)); the opposite of a function")
            answer = set(make_test("value", "") * make_opposite("false"))
            @test contains(answer, "\"passed\": 5")
            # A method for `Int` takes the calls with an `Int`, and the comparisons of two values stay.
            answer = set(make_test("value + 1", "::Int"))
            @test find_failed(answer) == Set(["number", "open"]) && last(find_edit_counts(answer)) == 2
            # The results from before the edit are kept.
            answer = ask("delete", "==(Int)")
            @test isempty(find_failed(answer)) && find_edit_counts(answer) == (0, 0)
            answer = set(make_test("nothing", ""))
            @test find_failed(answer) == Set(["number", "text", "open"]) && last(find_edit_counts(answer)) == 3
            answer = set(make_opposite("true"))
            @test find_failed(answer) == Set(["number", "text", "open", "opposite"]) && last(find_edit_counts(answer)) == 1
            answer = set(make_test("value", "") * make_opposite("false"))
            @test contains(answer, "\"passed\": 5") && find_edit_counts(answer) == (0, 0)
            # An own method for one struct leaves the call with a value of another type without a method.
            ask("delete", "==(Any)")
            answer = set("struct Color\n    red::Int\nend\n" * make_test("value.red", "::Color") * "function test_open()\n    return call_with(call_with(==, Color(3)), 3)::Bool\nend\n")
            @test isempty(find_failed(answer))
            answer = set("function test_open()\n    return call_with(call_with(==, 3), 3)::Bool\nend\n")
            @test contains(answer, "Giulia has no `==` of `Int64` with 1 value yet, and Julia has one") && contains(answer, "\"passed\": 2")
        end
    end

    @testset "a new equality of a struct runs the tests that hash its values" begin
        program = """
            struct Color
                red::Int
            end
            struct Point
                x::Int
            end
            function has_one_hash(a, b)
                return hash(a) == hash(b)
            end
            function is_same(a, b)
                return isequal(a, b)
            end
            function test_color()
                return has_one_hash(Color(1), Color(1)) && !has_one_hash(Color(1), Color(2))
            end
            function test_point()
                return has_one_hash(Point(1), Point(1))
            end
            function test_same()
                return is_same(Color(1), Color(1)) && !is_same(Color(1), Color(2))
            end
            function test_same_point()
                return is_same(Point(1), Point(1))
            end
            """
        with_both_servers() do ask
            set(input) = ask("set"; input)
            find_failed(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"outcome\": \"\w+\"", answer))
            @test contains(set(program), "\"passed\": 4")
            answer = set("function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red\nend")
            @test contains(answer, "no method fits the call hash(Color, UInt64)") && find_failed(answer) == Set(["color"]) && last(find_edit_counts(answer)) == 2
            answer = set("function Base.hash(color::Color, seed::UInt64)\n    return hash(color.red, seed)\nend")
            @test contains(answer, "\"passed\": 4") && last(find_edit_counts(answer)) == 1
            answer = set("function Base.hash(color::Color, seed::UInt64)\n    return hash(1, seed)\nend")
            @test find_failed(answer) == Set(["color"]) && last(find_edit_counts(answer)) == 1
            # `isequal` calls the own `==` until the struct has an own `isequal`, which hashes nothing.
            answer = set("function Base.isequal(a::Color, b::Color)\n    return true\nend")
            @test find_failed(answer) == Set(["color", "same"]) && last(find_edit_counts(answer)) == 1
            # A call with an exact type has the error at the edit.
            answer = set("function hash_color(color::Color)\n    return hash(color)\nend")
            @test find_edit_counts(answer)[2] == 0 && !contains(answer, "there is no method hash(Color, UInt64)")
            @test contains(ask("delete", "hash(Color, UInt64)"), "there is no method hash(Color, UInt64), and two equal values need one hash: the program has the method ==(Color, Color)")
        end
    end

    # The run selects a method with a type parameter for a value of an open type. A `Box` can lie in a `Box`, so an own `==` that compares the values can call itself, and it
    # needs a written result type. Each `isequal` gives a `Bool` and each `hash` a `UInt64`.
    @testset "a new equality with a type parameter counts for the functions that compare or hash a value of an open type" begin
        box = "struct Box{T}\n    value::T\nend\n"
        questions = """
            function is_equal(a, b)
                return a == b
            end
            function is_same(a, b)
                return isequal(a, b)
            end
            function get_hash(a)
                return hash(a)
            end
            function test_equal()
                return is_equal(1, 1.0)
            end
            function test_same()
                return is_same(1, 1.0)
            end
            function test_hash()
                return get_hash(1) == get_hash(1.0)
            end
            function test_sum()
                return 1 + 1 == 2
            end
            """
        circle = "==(Box{#1}, Box{#1}) calls itself and has no written result type"
        for (method, head, body, result, blocked_count, question) in (
                ("==(Box{#1}, Box{#1})", "Base.:(==)(a::Box{T}, b::Box{T})", "a.value == b.value", "::Bool", 2, "is_equal(Box([1]), Box([1]))"),
                ("isequal(Box{#1}, Box{#1})", "Base.isequal(a::Box{T}, b::Box{T})", "isequal(a.value, b.value)", "::Bool", 0, "is_same(Box([1]), Box([1]))"),
                ("hash(Box, UInt64)", "Base.hash(a::Box{T}, seed::UInt64)", "hash(a.value, seed)", "::UInt64", 0, "get_hash(Box([1])) == get_hash(Box([1]))"))
            make_method(result) = "function $head$result where {T}\n    return $body\nend\n"
            with_both_servers() do ask
                check(answer) = @test count(circle, answer) == (blocked_count > 0) && !contains(answer, "a fault in the server")
                # The method comes with a second edit, after the program ran, and then in one edit with the program.
                @test contains(ask("set"; input = box * questions), "\"passed\": 4")
                check(ask("set"; input = make_method("")))
                @test contains(ask("test", "--all"), "\"passed\": $(4 - blocked_count)")
                @test contains(ask("delete", method), "\"errors\": []") && contains(ask("test", "--all"), "\"passed\": 4")
                foreach(name -> ask("delete", name), ["is_equal(Any, Any)", "is_same(Any, Any)", "get_hash(Any)"])
                check(ask("set"; input = make_method("") * questions))
                @test contains(ask("test", "--all"), "\"passed\": $(4 - blocked_count)")
                # Two different arrays with equal numbers are equal only with the own method.
                answer = ask("set"; input = make_method(result) * "function test_box()\n    return $question\nend\n")
                @test contains(answer, "\"errors\": []") && contains(ask("test", "--all"), "\"passed\": 5")
                @test contains(ask("delete", method), "\"errors\": []") && contains(ask("test", "--all"), "\"passed\": 4")
            end
        end
    end

    @testset "an error in an own equality blocks the functions that compare a value of an open type" begin
        program = """
            struct Name
                text::String
                other
            end
            function is_same(a, b)
                return isequal(a, b)
            end
            function is_other(a, b)
                return !isequal((a, 1), b)
            end
            function is_known(a)
                return isequal(a, 1)
            end
            function find_same(items::Vector{Any}, value)
                return any(item -> isequal(item, value), items)
            end
            function test_same()
                return is_same(Name("a", 1), Name("a", 1)) && is_other(1, 2) && is_known(1.0) && find_same(Any[2, "a"], "a")
            end
            function test_sum()
                return 1 + 1 == 2
            end
            """
        equality(value; type = "") = "function Base.:(==)(a::Name, b::Name)$type\n    return $value\nend\n"
        circle = "==(Name, Name) calls itself and has no written result type"
        with_both_servers() do ask
            foreach(text -> ask("set"; input = text), ("function any(test, items::Vector{Any})::Bool\n    for item in items\n        if test(item)::Bool\n            return true\n        end\n    end\n    return false\nend\n", program))
            for (value, message) in ("a.txt == b.text" => "Name has no field txt", "a.other == b.other" => circle, "isequal(a.other, b.other)" => circle)
                answer = ask("set"; input = equality(value))
                @test contains(answer, message) && !contains(answer, "a fault in the server") && contains(ask("show", "==(Name, Name)"), value)
                @test contains(ask("test", "--all"), "\"passed\": 1")
                @test contains(ask("set"; input = equality(replace(value, "txt" => "text"); type = "::Bool")), "\"errors\": []") && contains(ask("test", "--all"), "\"passed\": 2")
            end
        end
    end

    @testset "an edit of `iterate` runs the tests with a loop over its values" begin
        program = """
            abstract type Items end
            struct Stack <: Items
                values::Vector{Int}
            end
            struct Countdown <: Items
                first::Int
            end
            function Base.iterate(stack::Stack, state::Int = 1)
                if state > length(stack.values)
                    return nothing
                end
                return (stack.values[state], state + 1)
            end
            function Base.iterate(countdown::Countdown)
                return iterate(countdown, countdown.first)
            end
            function Base.iterate(countdown::Countdown, state::Int)
                if state == 0
                    return nothing
                end
                return (state, state - 1)
            end
            function add_stack(stack::Stack)
                sum = 0
                for item in stack
                    sum = sum + item
                end
                return sum
            end
            function add_items(items::Items)
                sum = 0
                for item in items
                    sum = sum + item
                end
                return sum
            end
            function find_last(countdown::Countdown)
                last = 0
                for step in countdown
                    last = step
                end
                return last
            end
            function test_stack()
                return add_stack(Stack([1, 2, 3])) == 6
            end
            function test_countdown()
                return add_items(Countdown(3)) == 6
            end
            function test_array()
                sum = 0
                for item in [1, 2, 3]
                    sum = sum + item
                end
                return sum == 6
            end
            """
        with_both_servers() do ask
            set(input) = ask("set"; input)
            find_failed(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"outcome\": \"\w+\"", answer))
            @test contains(set(program), "\"passed\": 3")
            answer = set("function Base.iterate(stack::Stack, state::Int = 1)\n    if state > length(stack.values)\n        return nothing\n    end\n    return (stack.values[state], state + 2)\nend")
            @test find_failed(answer) == Set(["stack"]) && last(find_edit_counts(answer)) == 1
            answer = set("function Base.iterate(countdown::Countdown, state::Int)\n    if state == 1\n        return nothing\n    end\n    return (state, state - 1)\nend")
            @test find_failed(answer) == Set(["stack", "countdown"]) && last(find_edit_counts(answer)) == 1
            # Another type of the element is an error in the loop.
            answer = set("function Base.iterate(stack::Stack, state::Int = 1)\n    if state > length(stack.values)\n        return nothing\n    end\n    return (string(stack.values[state]), state + 1)\nend")
            @test contains(answer, "`+` needs two numbers, it gets Int and String")
            # A new method is the more special one for a value whose type only the run knows.
            answer = set("function Base.iterate(stack::Stack, state::Int = 1)\n    if state > length(stack.values)\n        return nothing\n    end\n    return (stack.values[state], state + 1)\nend\n" *
                         "struct Short <: Items\nend\nfunction Base.iterate(short::Short)\n    return nothing\nend\nfunction test_short()\n    return add_items(Short()) == 0\nend")
            @test find_failed(answer) == Set(["countdown"])
            # A loop uses the methods of both calls.
            for method in ("iterate(Countdown)", "iterate(Countdown, Int)")
                @test contains(ask("uses", method), "for step in countdown")
            end
            # The deletion of a method that a loop needs is an error of the loop.
            @test contains(ask("delete", "iterate(Stack, Int)"), "there is no method iterate(Stack); `for` calls it for the first element, so write `Base.iterate`")
        end
    end

    @testset "an edit of `lastindex` runs the tests with an `end` in an index of its values" begin
        program = """
            struct Steps <: AbstractVector{Int}
                last::Int
            end
            function Base.getindex(steps::Steps, place::Int)
                return place * 10
            end
            function Base.lastindex(steps::Steps)
                return steps.last
            end
            function open_value(value)::Any
                return value
            end
            function test_known()
                return Steps(3)[end] == 30
            end
            function test_before()
                return Steps(3)[end - 1] == 20
            end
            function test_open()
                return open_value(Steps(3))[end] == 30
            end
            function test_array()
                return [1, 2, 3][end] == 3
            end
            """
        with_both_servers() do ask
            set(input) = ask("set"; input)
            find_failed(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"outcome\": \"\w+\"", answer))
            @test contains(set(program), "\"passed\": 4")
            answer = set("function Base.lastindex(steps::Steps)\n    return steps.last + 1\nend")
            @test find_failed(answer) == Set(["known", "before", "open"]) && last(find_edit_counts(answer)) == 3
            for test in ("test_known", "test_before")
                @test contains(ask("uses", "lastindex(Steps)"), test)
            end
            @test contains(ask("delete", "lastindex(Steps)"), "an `end` in an index needs an array, a text or a value with a method of `Base.lastindex`, Steps gives Steps")
        end
    end

    @testset "an edit of a method of `∘` or `|>` runs only the tests that call it" begin
        make_compose(body, type = "") = "function Base.:∘(first$type, second$type)\n    return $body\nend\n"
        make_pipe(body, type = "") = "function Base.:|>(value$type, f)\n    return $body\nend\n"
        program = """
            struct Turn
                angle::Int
            end
            function call_with(f, first, second)
                return f(first, second)
            end
            function double(x::Int)
                return x * 2
            end
            function test_turn()
                return (Turn(1) ∘ Turn(2)).angle == 3
            end
            function test_open()
                return (call_with(∘, Turn(1), Turn(2))::Turn).angle == 3
            end
            function test_pipe()
                return (3 |> double)::Int == 6
            end
            function test_text()
                return ("a" |> ncodeunits)::Int == 1
            end
            function test_two()
                return 1 + 1 == 2
            end
            """
        with_both_servers() do ask
            find_failed(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"outcome\": \"failed\"", answer))
            set(input) = ask("set"; input)
            answer = set(program)
            @test contains(answer, "there is no method ∘(Turn, Turn); `f ∘ g` needs a method of the program") && contains(answer, "there is no method |>(Int, typeof(double)); `value |> f` needs a method of the program")
            answer = set(make_compose("Turn(first.angle + second.angle)", "::Turn") * make_pipe("f(value)"))
            @test contains(answer, "\"passed\": 5")
            answer = set(make_compose("Turn(first.angle - second.angle)", "::Turn"))
            @test find_failed(answer) == Set(["turn", "open"]) && last(find_edit_counts(answer)) == 2
            # A method for `Int` takes the one call with an `Int`, and after its end the results from before the edit are kept.
            answer = set(make_compose("Turn(first.angle + second.angle)", "::Turn") * make_pipe("0", "::Int"))
            @test find_failed(answer) == Set(["pipe"]) && last(find_edit_counts(answer)) == 1
            answer = ask("delete", "|>(Int, Any)")
            @test contains(answer, "\"passed\": 5") && find_edit_counts(answer) == (0, 0)
            answer = set(make_pipe("1"))
            @test find_failed(answer) == Set(["pipe"]) && last(find_edit_counts(answer)) == 2
            for reference in ("∘", "Base.:∘", "Base.:(∘)", "∘(Turn, Turn)", "Base.:(∘)(Turn, Turn)")
                @test contains(ask("show", reference), "function Base.:(∘)(first::Turn, second::Turn)")
            end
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

    @testset "an error in an own comparison blocks each comparison of open values that can reach it" begin
        comparisons = ["equal" => "a == b", "equal_number" => "a == 1", "equal_list" => "a == [1, 2]", "different" => "a != b", "less" => "a < b", "less_equal" => "a <= b",
                       "greater" => "a > b", "greater_equal" => "a >= b", "greater_number" => "a > 1", "before" => "isless(a, b)"]
        program = "struct Color\n    red::Int\nend\n" *
                  join("function compare_$name(a, b)\n    return $text\nend\nfunction test_$name()\n    return compare_$name(1, 2) isa Bool\nend\n" for (name, text) in comparisons)
        make_equality(field) = "function Base.:(==)(a::Color, b::Color)\n    return a.$field == b.red\nend\n"
        make_order(field) = "function Base.isless(a::Color, b::Color)\n    return a.$field < b.red\nend\n"
        with_both_servers() do ask
            list_blocked(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"error_in\"", answer))
            @test isempty(list_blocked(ask("set"; input = program * make_equality("red") * make_order("red"))))
            # `<=` is `(a < b) | (a == b)`, and the elements of two arrays can be colors.
            @test list_blocked(ask("set"; input = make_equality("green"))) == Set(["equal", "equal_list", "different", "less_equal", "greater_equal"])
            @test isempty(list_blocked(ask("set"; input = make_equality("red"))))
            @test list_blocked(ask("set"; input = make_order("green"))) == Set(["less", "less_equal", "greater", "greater_equal", "greater_number", "before"])
            @test isempty(list_blocked(ask("set"; input = make_order("red"))))
        end
    end

    @testset "an error in an own comparison blocks each function that has a comparison as a value which can reach it" begin
        comparisons = ["equal" => "==", "different" => "!=", "less" => "<", "less_equal" => "<=", "greater" => ">", "greater_equal" => ">=", "before" => "isless"]
        program = "struct Color\n    red::Int\nend\nfunction call_two(f, a, b)\n    return f(a, b)\nend\n" *
                  join("function test_$name()\n    return call_two($text, 1, 2) isa Bool\nend\nfunction test_inner_$name()\n    return call_two((a, b) -> call_two($text, a, b), 1, 2) isa Bool\nend\n"
                       for (name, text) in comparisons)
        make_method(name, result) = "function Base.:($name)(a::Color, b::Color)\n    return $result\nend\n"
        # The own method, and the comparisons whose tree of the language can call it.
        reached = ["==" => ["equal", "different", "less_equal", "greater_equal"], "<" => ["less", "less_equal", "greater", "greater_equal"], "<=" => ["less_equal", "greater_equal"],
                   "isless" => ["less", "less_equal", "greater", "greater_equal", "before"], ">" => ["greater"], ">=" => ["greater_equal"], "!=" => ["different"]]
        with_both_servers() do ask
            list_blocked(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"error_in\"", answer))
            @test isempty(list_blocked(ask("set"; input = program)))
            for (name, blocked) in reached
                answer = ask("set"; input = make_method(name, "missing_name"))
                @test list_blocked(answer) == Set([blocked; "inner_" .* blocked])
                @test contains(answer, "\"blocked_count\": $(2 * length(blocked))")
                answer = ask("set"; input = make_method(name, "a.red == b.red"))
                @test isempty(list_blocked(answer)) && contains(answer, "\"blocked_count\": 0")
            end
        end
    end

    # The run selects the default constructor `new Entry(Any, Any)`, which changes each value into the type of its field.
    @testset "an error in an own conversion blocks each function that calls a constructor with an open value" begin
        parts = """
            struct Shade
                level::Int
            end
            struct Tint
                level::Int
            end
            struct Entry
                shade::Shade
                size::Int
            end
            struct Couple{T}
                shade::Shade
                item::T
            end
            function hide(value)::Any
                return value
            end
            function Entry(value::String, size::Int)
                return Entry(Shade(size), size)
            end
            function Entry(value)
                return Entry(value, 1)
            end
            function Entry(; shade)
                return Entry(shade, 1)
            end
            function make_couple(type::Type{T}, value) where {T}
                return Couple{T}(value, 2)
            end
            function test_exact()
                return Entry(Shade(3), 1).size == 1
            end
            """
        forms = ["method" => "Entry(hide(Shade(3)))", "call" => "Entry(hide(Shade(3)), 2)", "keyword" => "Entry(; shade = hide(Shade(3)))", "list" => "Entry(Any[Shade(3), 2]...)",
                 "closure" => "(value -> Entry(value, 2))(hide(Shade(3)))", "braces" => "Couple{Int}(hide(Shade(3)), 2)",
                 "parameter" => "make_couple(Int, hide(Shade(3)))", "open_parameter" => "make_couple(hide(Int), hide(Shade(3)))"]
        tests = join("function test_$name()\n    return $text.shade.level == 3\nend\n" for (name, text) in forms)
        make_conversion(level) = "function Base.convert(::Type{Shade}, value::Tint)::Shade\n    return Shade($level)\nend\n"
        with_both_servers() do ask
            list_blocked(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"error_in\": \"convert\(Type\{Shade\}, Tint\)\"", answer))
            answer = ask("set"; input = parts * tests * make_conversion("missing_level"))
            @test list_blocked(answer) == Set(first.(forms))
            # The server knows the blocked tests before it compiles something.
            @test contains(answer, "\"tests\": {\"passed\": 1, \"problems\": [], ") && contains(answer, "\"ran_count\": 1}")
            @test contains(ask("set"; input = make_conversion("value.level")), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": $(length(forms) + 1), \"problems\": []")
            @test list_blocked(ask("set"; input = make_conversion("missing_level"))) == Set(first.(forms))
        end
    end

    @testset "a build names the error in an own comparison that a function as a value can reach" begin
        folder = mktempdir()
        with_new_server(folder; seed = 7) do send
            _, answer = send("set", "main"; input = "function hide(value)\n    return value\nend\nfunction Base.:(<)(a, b::Shape)\n    return true\nend\nfunction start_run(arguments::Vector{String})\n    hide(>=)\n    return 0\nend")
            @test contains(answer, "there is no type Shape") && contains(answer, "\"blocked_count\": 1")
            code, answer = send("build", "main", "start_run(Vector{String})", joinpath(folder, "program"))
            @test code == 1 && contains(answer, "start_run(Vector{String}) reaches errors\\n<(Any, Shape), line 1: there is no type Shape")
        end
    end

    @testset "a type that does not exist in a method blocks only the tests that ask for this method" begin
        shapes = "struct Square\n    size::Int\nend\nstruct Box{T}\n    value::T\nend\nstruct Broken\n    part::Missing\nend\n"
        circle = "struct Circle\n    size::Int\nend\n"
        program = """
            function has_area(value)
                return hasmethod(area, Tuple{typeof(value)}) || hasmethod(area, Tuple{typeof(value),Int})
            end
            function test_question()
                return !has_area("a text")
            end
            function test_sum()
                return 1 + 1 == 2
            end
            """
        make_method(types) = "function area($types)\n    return 1\nend\n"
        # The block of the question needs the number of `Circle` in the first group. It needs no number of a type inside a type with an error, and no code of a method.
        blocking = ["Circle", "Union{Circle,Square}", "Vector{Circle}", "Box{Circle}", "Box{Int,Int}"]
        answered = ["Square", "Broken", "Box{Broken}"]
        with_both_servers() do ask
            list_blocked(answer) = [String(found[1]) => String(found[2]) for found in eachmatch(r"\{\"test\": \"(\w+)\(\)\", \"error_in\": \"([^\"]*)", answer)]
            ask("set"; input = shapes * program * make_method("shape::Int"))
            for type in [blocking; answered]
                answer = ask("set"; input = make_method("shape::$type"))
                @test list_blocked(answer) == (type in blocking ? ["test_question" => "area($type)"] : [])
                answer = ask("test", "--all")
                @test contains(answer, "\"passed\": $(type in blocking ? 1 : 2), \"problems\": []")
                ask("delete", "area($type)")
            end
            # The block of a method with type parameters also needs the number of each limit, here behind a value that always fits.
            for (head, slot, is_blocking) in (("shape::T) where {T<:Circle}", "area(Circle)", true), ("shape::Box{T}) where {T<:Circle}", "area(Box{<:Circle})", true),
                                              ("shape::Vector{T}) where {T}", "area(Vector)", false), ("shape::Int, count::T) where {T<:Union{Int,Circle}}", "area(Int, Union{Circle,Int})", true),
                                              ("shape::Vector{T}, count::S) where {T,S<:Union{Int,Vector{T}}}", "area(Vector{#1}, Union{Int,Vector{#1}})", false))
                @test list_blocked(ask("set"; input = "function area($head\n    return 1\nend\n")) == (is_blocking ? ["test_question" => slot] : [])
                @test contains(ask("test", "--all"), "\"passed\": $(is_blocking ? 1 : 2), \"problems\": []")
                @test contains(ask("delete", slot), "\"blocked_count\": 0")
            end
            answer = ask("set"; input = "function area(shape::Square)\n    return missing_name\nend\n")
            @test contains(answer, "there is no variable or constant missing_name") && isempty(list_blocked(answer))
            # An edit brings the struct, and the next one takes it away. The server then gives the name in the method a number.
            @test list_blocked(ask("set"; input = make_method("shape::Circle"))) == ["test_question" => "area(Circle)"]
            @test isempty(list_blocked(ask("set"; input = circle)))
            @test contains(ask("test", "--all"), "\"passed\": 2, ")
            blocked = list_blocked(ask("delete", "Circle"))
            @test length(blocked) == 1 && blocked[1][1] == "test_question" && startswith(blocked[1][2], "area(Circle")
            @test contains(ask("test", "--all"), "\"passed\": 1, \"problems\": []")
        end
    end

    @testset "a type that does not exist in an own comparison blocks only the tests that call hash with an open value" begin
        program = """
            struct Square
                size::Int
            end
            function hide(value)
                return value
            end
            function call_one(f, value)
                return f(value)
            end
            function hash_either(value::Union{Int,Square})
                return hash(value)
            end
            function test_open()
                return hash(hide(1)) == hash(1)
            end
            function test_seed()
                return hash(hide(1), UInt64(3)) == hash(1, UInt64(3))
            end
            function test_elements()
                return hash(Any[1, 2]) == hash([1, 2])
            end
            function test_value()
                return call_one(hash, 1) == hash(1)
            end
            function test_either()
                return hash_either(1) == hash(1)
            end
            function test_equal()
                return isequal(hide(1), 1)
            end
            """
        open_tests = Set(["open", "seed", "elements", "value"])
        with_both_servers() do ask
            list_blocked(answer) = Set(String(found[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"error_in\"", answer))
            ask("set"; input = program)
            for (name, types, blocked) in (("==", "Circle, Circle", open_tests), ("isequal", "Circle, Circle", open_tests), ("==", "Union{Circle,Square}, Square", union(open_tests, ["either"])))
                first_type, second_type = match(r"(.*), (.*)", types)
                answer = ask("set"; input = "function Base.:($name)(a::$first_type, b::$second_type)\n    return true\nend\n")
                @test list_blocked(answer) == blocked && contains(answer, "\"error_in\": \"$name($types)\"")
                @test contains(ask("test", "--all"), "\"passed\": $(6 - length(blocked)), \"problems\": []")
                ask("delete", "$name($types)")
            end
            # The question needs no code of the method.
            @test isempty(list_blocked(ask("set"; input = "function Base.:(==)(a::Square, b::Square)\n    return missing_name\nend\n")))
        end
    end

    @testset "an error in an own comparison with a written result type blocks only the tests that can call it" begin
        # No answer about the type of a call reads the body of such a method, so the check of a body names the methods that the run can call.
        program = """
            struct Label
                text::String
            end
            function hide(value)::Any
                return value
            end
            function call_two(f, a, b)
                return f(a, b)
            end
            function test_open()
                return isequal(hide(1), hide(1))
            end
            function test_elements()
                return isequal(Any[1], Any[1])
            end
            function test_value()
                return call_two(isequal, 1, 1)::Bool
            end
            function is_same(a::Union{Int,Label}, b::Union{Int,Label})
                return isequal(a, b)
            end
            function test_union()
                return is_same(1, 1)
            end
            function test_known()
                return isequal(1, 1)
            end
            """
        method(name, body) = "function Base.:($name)(a::Label, b::Label)::Bool\n    return $body\nend\n"
        with_both_servers() do ask
            list_blocked(answer) = Set(String(found[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"error_in\"", answer))
            ask("set"; input = program)
            for name in ("==", "isequal"), is_new in (true, false)
                is_new || ask("set"; input = method(name, "a.text == b.text"))
                answer = ask("set"; input = method(name, "a.word == b.text"))
                @test list_blocked(answer) == Set(["open", "elements", "value", "union"]) && contains(answer, "\"error_in\": \"$name(Label, Label)\"")
                answer = ask("test", "--all")
                @test contains(answer, "\"passed\": 1, \"problems\": []") && !contains(answer, "a fault in the server")
                ask("set"; input = method(name, "a.text == b.text"))
                @test contains(ask("test", "--all"), "\"passed\": 5, \"problems\": [], \"blocked\": []")
                ask("delete", "$name(Label, Label)")
            end
        end
    end

    @testset "the result of a test depends on each selection without a winner whose exception it takes" begin
        # Two methods fit the open values, and none wins. A `catch` takes the exception, so the test passes, and it must run again when an edit gives the call another end.
        program = """
            function open_value(value)::Any
                return value
            end
            function test_call()
                result = 0
                try
                    result = add_part(open_value(1), open_value(1))::Int
                catch
                    result = 3
                end
                return result == 3
            end
            function test_question()
                value = open_value(1)
                return !hasmethod(add_part, Tuple{typeof(value),typeof(value)})
            end
            """
        first_methods = "function add_part(first::Int, second)\n    return 1\nend\nfunction add_part(first, second::Int)\n    return 2\nend\n"
        # The record of a test has one row for the same selection. A row has the types of all arguments, so 17,000 rows of this call do not fit into the record.
        others = join((", a$index" for index in 3:62))
        many = """
            function add_many(first::Int, second$others)
                return 1
            end
            function add_many(first, second::Int$others)
                return 2
            end
            function test_many()
                count = 0
                value = open_value(1)
                for index in 1:17000
                    try
                        count = count + add_many(value$(", value"^61))::Int
                    catch
                        count = count + 3
                    end
                end
                return count == 51000
            end
            """
        make_method(result) = "function add_part(first::Int, second::Int)\n    return $result\nend\n"
        list_failed(answer) = sort([String(found[1]) for found in eachmatch(r"\{\"test\": \"(\w+)\(\)\", \"outcome\": \"failed\"", answer)])
        with_both_servers() do ask
            @test contains(ask("set"; input = first_methods * program), "\"passed\": 2, \"problems\": []")
            for (input, failed) in (make_method(4) => ["test_call", "test_question"], make_method(3) => ["test_question"], make_method(5) => ["test_call", "test_question"])
                @test list_failed(ask("set"; input)) == failed
                @test list_failed(ask("test", "--all")) == failed
            end
            for (method, failed) in ("add_part(Int, Int)" => [], "add_part(Any, Int)" => ["test_call", "test_question"])
                @test list_failed(ask("delete", method)) == failed
                @test list_failed(ask("test", "--all")) == failed
            end
            ask("delete", "add_part(Int, Any)")
            @test contains(ask("set"; input = first_methods * many), "\"passed\": 3, \"problems\": []")
        end
    end

    @testset "a comparison that reaches an own method through a tree of the language has the error of this call" begin
        start = "struct Color\n    red::Int\nend\nfunction hide(x)::Any\n    return x\nend\nfunction call_two(f, a, b)\n    return f(a, b)\nend\n"
        test(call) = "function test_call()\n    return ($call) isa Bool\nend\n"
        no_value = "==(Any, Any) gives no value"
        with_both_servers() do ask
            find_message(answer) = (found = match(r"\"slot\": \"test_call\(\)\", \"line\": 2, \"message\": \"([^\"]*)", answer); found === nothing ? "" : String(found[1]))
            set_test(call) = find_message(ask("set"; input = test(call)))
            ask("set"; input = start * "function Base.:(==)(a::Color, b::Color)\n    x = 1\nend\n")
            foreach(call -> (@test startswith(set_test(call), no_value)), ("hide(1) == hide(1)", "hide(1) != 1", "Any[1] == hide([1])", "(1, 2) == hide((1, 2))"))
            @test startswith(set_test("call_two(!=, 1, 1)"), "!= is no value here: $no_value")
            @test set_test("1 == hide(1)") == ""
            # The run compares the types in a tuple with those of an own method, so such a method refuses no call.
            ask("set"; input = "function Base.:(==)(a::Color, b::Color)\n    return true\nend\nfunction Base.:(==)(a::@NamedTuple{size::Int}, b::Color)\n    return true\nend\n")
            foreach(call -> (@test set_test(call) == ""), ("hide(1) == hide(1)", "hide(1) != 1", "[1] == hide([1])", "hide(1) <= 2", "call_two(==, 1, 1)", "call_two(>=, 1, 1)", "hide(1) < hide(2)",
                                                            "Color(1) == hide(1)", "call_two(+, 1, 1)", "call_two(==, (size = 1,), Color(1))", "hide((size = 1,)) == hide(Color(1))"))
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
            # A call through a method of the language or of a default value is a call of the own method, also when this method or the caller has an error or
            # waits for one.
            ask("set"; input = "struct Card\n    rank::Int\nend\nfunction get_wrong()\n    return missing_name\nend\n" *
                               "function Base.:(==)(card::Card, rank::Int)\n    return card.rank == rank\nend\n" *
                               "function Base.isless(card::Card, rank::Int)\n    return card.rank < rank\nend\n" *
                               "function count_points(card::Card, factor::Int = 2)\n    return card.rank * factor\nend\n" *
                               "function is_other(card::Card)\n    return card != 2\nend\nfunction is_below(card::Card)\n    get_wrong()\n    return card < 2\nend\n" *
                               "function count_twice(card::Card)\n    get_wrong()\n    return count_points(card)\nend")
            for body in ("true", "missing_name", "get_wrong()")
                ask("set"; input = "function Base.:(==)(card::Card, rank::Int)\n    return $body\nend\nfunction Base.isless(card::Card, rank::Int)\n    return $body\nend\n" *
                                   "function count_points(card::Card, factor::Int = 2)\n    return $body\nend")
                for (method, caller) in ("==(Card, Int)" => "is_other(Card)", "isless(Card, Int)" => "is_below(Card)", "count_points(Card, Int)" => "count_twice(Card)")
                    @test contains(ask("show", method), "\"callers\": [\"$caller\"]")
                    @test contains(ask("uses", method), "\"slot\": \"$caller\"")
                end
            end
            ask("delete", "is_other", "is_below", "count_twice", "count_points", "==(Card, Int)", "isless(Card, Int)", "get_wrong", "Card")
            # A function that calls itself is one of its callers.
            ask("set"; input = "function count_down(x::Int)::Int\n    if x == 0\n        return 0\n    end\n    return count_down(x - 1)\nend")
            @test contains(ask("show", "count_down"), "\"callers\": [\"count_down(Int)\"]")
            # An operation of the language has no definition that an edit can change.
            ask("delete", "+")
            ask("rename", "length", "size")
        end
    end

    @testset "each command names a method of `:`" begin
        with_both_servers() do ask
            answer = ask("set"; input = """
                struct Mark
                    place::Int
                end
                function Base.:(:)(first::Mark, last::Mark)
                    return last.place - first.place
                end
                function test_distance()
                    return Mark(1):Mark(4) == 3
                end
                function test_loop()
                    count = 0
                    for place in 1:3
                        count = count + place
                    end
                    return count == 6
                end
                """)
            @test contains(answer, "\"passed\": 2")
            for reference in (":", "Base.:(:)", ":(Mark, Mark)", "Base.:(:)(Mark, Mark)")
                @test contains(ask("show", reference), "function Base.:(:)(first::Mark, last::Mark)")
            end
            uses = ask("uses", "Base.:(:)(Mark, Mark)")
            @test contains(uses, "test_distance()") && !contains(uses, "test_loop()")
            answer = ask("set"; input = "function Base.:(:)(first::Mark, last::Mark)\n    return last.place + first.place\nend")
            @test find_edit_counts(answer)[2] == 1 && contains(answer, "\"test\": \"test_distance()\", \"outcome\": \"failed\"")
            ask("delete", "Base.:(:)(Mark, Mark)")
            @test contains(ask("show", "test_distance"), "there is no method :(Mark, Mark)")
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
            @test contains(set("function (limit::Limit)(value::Int)\n    return value >= limit.bound\nend"), "\"passed\": 4")
        end
    end

    @testset "the conditions, the declarations and the record of a test hold for a method of the call of a struct" begin
        program = """
            const LIBC = "libc.so.6"
            abstract type Test end
            struct AtLeast <: Test
                bound::Int
            end
            struct Below <: Test
                bound::Int
                action::Function
            end
            mutable struct Counter
                count::Int
                action::Function
            end
            function rest()
                return
            end
            function ask_parent()
                ccall((:getppid, LIBC), Cint, ())
                return
            end
            function add_one(counter::Counter)
                counter.count = counter.count + 1
                return
            end
            function keep_all(counter::Counter)
                return
            end
            function (limit::AtLeast)(value::Int)
                requires(value > 0)
                provides(result -> result || value < limit.bound)
                return value >= limit.bound
            end
            function (below::Below)(value::Int, factor::Int = 2)
                declares(no_outside_effect)
                below.action()
                return value * factor < below.bound
            end
            function (counter::Counter)()
                declares(reads_only)
                counter.action(counter)
                return counter.count
            end
            function call(test, value::Int)
                return test(value)
            end
            function find_test(index::Int)::Test
                if index == 1
                    return AtLeast(2)
                end
                return Below(5, rest)
            end
            function test_known()
                return AtLeast(2)(3) && Below(5, rest)(2)
            end
            function test_open()
                return call(AtLeast(2), 3)::Bool
            end
            function test_above()
                return find_test(1)(3)::Bool && find_test(2)(2)::Bool
            end
            function test_condition()
                return call(AtLeast(2), 0)::Bool
            end
            function test_outside()
                return call(Below(20, ask_parent), 7)::Bool
            end
            function test_quiet()
                return Counter(1, keep_all)() == 1
            end
            function test_change()
                return Counter(1, add_one)() == 2
            end
            function test_made()
                return length(AtLeast[]) == 0
            end
            """
        with_both_servers() do ask
            set(text) = ask("set"; input = text)
            get_outcome(answer, test) = (found = match(Regex("\"test\": \"\\Q$test()\\E\", \"(?:outcome|error_in)\": \"([^\"]*)\""), answer); found === nothing ? "passed" : found.captures[1])
            answer = set(program)
            tests = ["test_known", "test_open", "test_above", "test_condition", "test_outside", "test_quiet", "test_change", "test_made"]
            @test get_outcome.(answer, tests) == ["passed", "passed", "passed", "stopped", "stopped", "passed", "stopped", "passed"]
            for (name, parts) in ("test_condition" => ["value > 0", "(::AtLeast)(Int)"], "test_outside" => ["no_outside_effect", "(::Below)(Int, Int)"], "test_change" => ["reads_only", "(::Counter)()"])
                problem = ask("explain", name)
                @test all(part -> contains(problem, part), parts) && !contains(problem, "::(")
            end
            # The three tests that ran the method run again, and the results of the two others that stop stay. A report names the first difference.
            answer = set("function (below::Below)(value::Int, factor::Int = 3)\n    return value * factor < below.bound\nend")
            @test find_edit_counts(answer)[2] == 3
            @test get_outcome.(answer, ["test_known", "test_above", "test_outside"]) == ["failed", "failed", "failed"]
            @test contains(ask("explain", "test_known"), "Below(5, ")
            # A method with fewer types does not win, so it changes no selection of a test. A test that can meet a value of the struct compiles its new entry.
            answer = set("function (test::Test)(value::Int)\n    return false\nend")
            @test get_outcome.(answer, ["test_open", "test_above", "test_known"]) == ["passed", "failed", "failed"]
            set("function (test::Test)(value::String)\n    return false\nend")
            ask("show", "(::Below)(Int, Int)")
            # Without the method, the general one takes the call.
            answer = ask("delete", "(::AtLeast)(Int)")
            @test get_outcome.(answer, ["test_open", "test_condition"]) == ["failed", "failed"]
        end
    end

    @testset "an error in a method of the call of a struct blocks each function that can meet a value of the struct in the place of an open type" begin
        program = """
            abstract type Test end
            struct AtLeast <: Test
                bound::Int
            end
            struct Below <: Test
                bound::Int
            end
            struct Holder
                tests::Vector{AtLeast}
            end
            function (limit::AtLeast)(value::Int)
                return value >= limit.bound
            end
            function (below::Below)(value::Int, factor::Int = 1)
                return value * factor < below.bound
            end
            function call(test, value::Int)
                return test(value)
            end
            function make_test(bound::Int)
                return AtLeast(bound)
            end
            function make_test(bound::String)
                return AtLeast(1)
            end
            function make_holder()
                return Holder([AtLeast(1)])
            end
            function keep(value)
                return value
            end
            function pass_value(value)
                return keep(make_test(value))
            end
            function test_known()
                return AtLeast(2)(3)
            end
            function test_field()
                return AtLeast(2).bound == 2
            end
            function test_open()
                return call(AtLeast(2), 3)::Bool
            end
            function test_above()
                tests = Test[]
                push!(tests, AtLeast(2))
                return tests[1](3)::Bool
            end
            function test_holder()
                return keep(make_holder()) isa Holder
            end
            function test_selected()
                values = Any[]
                push!(values, 1)
                return pass_value(values[1]) isa AtLeast
            end
            function test_closure()
                limit = AtLeast(2)
                keep_limit = () -> keep(limit)
                return keep_limit() isa AtLeast
            end
            function test_tuple()
                return keep((1, AtLeast(2))) isa Tuple{Int,AtLeast}
            end
            function test_text()
                return keep("a") isa String
            end
            function test_below()
                return call(Below(5), 2)::Bool
            end
            """
        with_both_servers() do ask
            set(text) = ask("set"; input = text)
            list_blocked(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"(\w+)\(\)\", \"error_in\"", answer))
            @test isempty(list_blocked(set(program)))
            is_blocked = Set(["test_known", "test_open", "test_above", "test_holder", "test_selected", "test_closure", "test_tuple"])
            @test list_blocked(set("function (limit::AtLeast)(value::Int)\n    return value >= other\nend")) == is_blocked
            @test contains(ask("explain", "test_holder"), "test_holder() can not run, because (::AtLeast)(Int) has an error")
            # A method that calls a function with an error is as one with an error.
            set("function (limit::AtLeast)(value::Int)\n    return find_bound(limit) <= value\nend\nfunction find_bound(limit::AtLeast)\n    return limit.bound\nend")
            @test list_blocked(set("function find_bound(limit::AtLeast)\n    return limit.other\nend")) == is_blocked
            @test isempty(list_blocked(set("function find_bound(limit::AtLeast)\n    return limit.bound\nend")))
            # A method of default values has the errors of its method.
            @test list_blocked(set("function (below::Below)(value::Int, factor::Int = 1)\n    return other\nend")) == Set(["test_below", "test_above"])
        end
    end

    # A call of `grow` for such a type has a message, but not behind a call of a function with an error. The function then names the code of `grow` for the type, which has no tree and an
    # empty answer. Each walk from a function to those that it calls comes to this code.
    @testset "a call for a type with too many types inside each other behind a call of a function with an error" begin
        program = """
            struct Step
                size::Int
            end
            struct Box{T}
                item::T
            end
            function (step::Step)(value::Int)
                return value + step.size
            end
            function find_size()
                return 1
            end
            function test_step()
                return Step(1)(2) == 3
            end
            """
        growth = """
            function grow(item::T) where {T}
                deep = Box(Box(Box(Box(Box(Box(Box(Box(Box(1)))))))))
                find_size()
                return grow(deep)
            end
            function start_growth(value::Int)
                deep = Box(Box(Box(Box(Box(Box(Box(Box(Box(value)))))))))
                find_size()
                return grow(deep)
            end
            """
        wrong_size = "function find_size()\n    return other\nend"
        list_errors(answer) = sort([String(found.captures[1]) for found in eachmatch(r"\"slot\": \"([^\"]+)\", \"line\": \d+, \"message\"", answer)])
        limit = "which has more than 8 types inside each other, is not in the language yet"
        with_both_servers() do ask
            set(text) = ask("set"; input = text)
            answer = set(program * growth)
            @test list_errors(answer) == ["grow(Any)", "start_growth(Int)"] && contains(answer, limit)
            answer = set(wrong_size)
            @test list_errors(answer) == ["find_size()"] && !contains(answer, limit)
            # The callers of the method of a struct.
            answer = set("function (step::Step)(value::Int)\n    return value + other\nend")
            @test list_errors(answer) == ["(::Step)(Int)", "find_size()"] && contains(answer, "\"test\": \"test_step()\"")
            @test contains(ask("explain", "test_step"), "test_step() can not run, because (::Step)(Int) has an error")
            @test list_errors(set("function find_size()\n    return 1\nend")) == ["(::Step)(Int)", "grow(Any)", "start_growth(Int)"]
        end
        with_new_server(mktempdir(); seed = 7) do send
            is_good((code, answer)) = code == 0 && !contains(answer, "a fault in the server")
            @test is_good(send("set", "main"; input = program))
            @test is_good(send("branch", "growth", "main"))
            @test is_good(send("set", "growth"; input = wrong_size * "\n" * growth))
            # The definitions that a merged one uses, and the code that stays in the store.
            for name in ("grow", "start_growth")
                @test is_good(send("branch", "with $name", "main"))
                @test is_good(send("merge", "growth", "with $name", "--only", name))
            end
            @test is_good(send("collect"))
        end
    end

    @testset "a program that runs takes an edit of a method of the call of a struct" begin
        program = """
            struct State
                position::Int
            end
            struct Move
                distance::Int
            end
            function (move::Move)(state::State)
                return State(state.position + move.distance)
            end
            function apply(change, state::State)
                return change(state)::State
            end
            function make_state()
                return State(0)
            end
            function advance(state::State)
                return apply(Move(2), state)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`))
                @test contains(readline(process), "\"called (::Move)(Any)\"")
                @test [readline(process) for _ in 0:5] == ["{\"step\": $step, \"state\": {\"position\": $(2step)}}" for step in 0:5]
                send("set", "main"; input = replace(program, "position + move" => "position - move"))
                line = readline(process)
                while !startswith(line, "{\"program\"")
                    line = readline(process)
                end
                @test contains(line, "(::Move)(State)") && !contains(line, "::(")
                positions = [parse(Int, match(r"-?\d+}", readline(process)).match[1:end-1]) for _ in 1:3]
                @test diff(positions) == [-2, -2]
                kill(process)
                wait(process)
            end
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
            @test contains(answer, "{\"call\": \"<=(Color(1), Color(2))\", \"expression\": null}") && contains(answer, "\"expression\": \"a.red ÷ (b.red - 2)\"")
            ask("set"; input = "function scale(x::Int, factor::Int = 2)\n    return x + factor\nend")
            answer = ask("explain", "test_scale")
            @test contains(answer, "{\"call\": \"scale(4, 2)\", \"place\": \"result\", \"before\": \"8\", \"now\": \"6\"")
            @test contains(answer, "[{\"call\": \"scale(4)\", \"expression\": null}, {\"call\": \"test_scale()\", \"expression\": \"scale(4)\"}]")
        end
    end

    @testset "an error in a method of `convert` stops each function that has a place for it" begin
        # The compiler knows the type of the place in the first two functions, and only the run finds it in the others.
        places = ["known" => "disc.limit = value\n    return disc.limit.size", "result" => "return make_limit(value).size", "field" => "open_disc.limit = value\n    return disc.limit.size",
                  "name" => "setproperty!(open_disc, name, value)\n    return disc.limit.size", "element" => "limits[1] = value\n    return limits[1].size", "push" => "push!(limits, value)\n    return limits[2].size",
                  "value" => "write_by(push!, limits, value)\n    return limits[2].size",
                  "struct" => "return Spot{T}(value).item.size", "array" => "return T[value][1].size", "typed" => "return give(T, value).size"]
        make_functions(name, body) = """
            function use_$name(disc::Disc, open_disc::Any, limits::Any, name::Symbol, ::Type{T}, value) where {T}
                $body
            end
            function test_$name()
                disc = Disc(Radius(1))
                return use_$name(disc, disc, Radius[Radius(1)], :limit, Radius, 2) == 2
            end
            """
        program = """
            struct Radius
                size::Int
            end
            mutable struct Disc
                limit::Radius
            end
            struct Spot{T}
                item::T
            end
            function make_limit(value)::Radius
                return value
            end
            function give(::Type{T}, value)::T where {T}
                return value
            end
            function write_by(action, items::Any, value::Any)
                action(items, value)
                return nothing
            end
            """ * join(make_functions(name, body) for (name, body) in places)
        good, wrong = ("function Base.convert(::Type{Radius}, value::Int)\n    return Radius($part)\nend" for part in ("value", "value.length"))
        names = sort(["test_$name" for (name, _) in places])
        with_both_servers() do ask
            find_blocked() = sort([String(test[1]) for test in eachmatch(r"\{\"test\": \"(test_\w+)\(\)\", \"error_in\"", ask("test"))])
            @test contains(ask("set"; input = program * good), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": $(length(places)),")
            answer = ask("set"; input = wrong)
            @test count("\"message\"", answer) >= 1 && contains(answer, "convert(Type{Radius}, Int)") && !contains(answer, "fault in the server")
            @test find_blocked() == names
            @test contains(ask("set"; input = good), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": $(length(places)),")
            # The program can also start with the error.
            ask("delete", "convert(Type{Radius}, Int)"), ask("set"; input = wrong)
            @test find_blocked() == names
            @test contains(ask("set"; input = good), "\"passed\": $(length(places)),")
        end
    end

    @testset "a `convert` that stops for the type of a place gives a warning at the place" begin
        program = """
            abstract type Length end
            struct Radius <: Length
                size::Int
            end
            function get_radius()::Radius
                return 1
            end
            function make_list()
                return Radius[1, 2]
            end
            function test_result()
                return get_radius().size == 1
            end
            function test_list()
                return length(make_list()) == 2
            end
            function test_nothing()
                return true
            end
            """
        good, wrong = ("function Base.convert(::Type{T}, value::Int) where {T<:Length}\n    return T($parts)\nend" for parts in ("value", "value, value"))
        with_both_servers() do ask
            find_warnings(answer) = [(found[1], found[2]) for found in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*), so the run stops there\"\}", answer)]
            reason = "convert(Type{T}, Int) with T = Radius, line 2: Radius has 1 fields, it gets 2 values"
            answer = ask("set"; input = program * wrong)
            @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 1")
            @test find_warnings(answer) == [("get_radius()", reason), ("make_list()", reason)]
            @test contains(ask("explain", "test_result()"), "MethodError")
            answer = ask("set"; input = good)
            @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 3") && find_warnings(answer) == []
            @test find_warnings(ask("set"; input = wrong)) == [("get_radius()", reason), ("make_list()", reason)]
        end
    end
end
