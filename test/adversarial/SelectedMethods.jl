# Which method a call selects, and which stop it gives when none fits: calls with a list, `invoke`, `hasmethod`, keywords and default values.
#
# The cases share one server, and each one has the branches of its commands for itself.

load_helpers("CaseServer")

# ListCallOfMissingFunction
#
# The call of a function that the program does not have gives an error of the edit, also when only the run knows the count of its list, `no_such(items...)`, and when
# the keywords come from a value (fault 137). So a wrong name, or a function that an edit deletes, never stays without a message.

@testset "a call with a list names a function that the program does not have" begin
    calls = ["no_such(items...)", "no_such(1, items...)", "no_such(items...; width = 1)", "no_such(1; options...)", "no_such(; options...)", "no_such(items...; options...)", "no_such(; (width = 1,)...)"]
    with_case("ListCallOfMissingFunction") do send, _
        for (index, call) in enumerate(calls)
            @testset "$call" begin
                send("branch", "case-$index", "main")
                code, answer = send("set", "case-$index", "--all"; input = "function call_it(items::Vector{Int}, options::NamedTuple)\n    return $call\nend\n")
                @test code == 0 && contains(answer, "there is no function or struct no_such")
            end
        end
        @testset "an edit deletes the called function" begin
            send("branch", "deleted", "main")
            code, answer = send("set", "deleted", "--all"; input = "function add_two(a, b)\n    return a + b\nend\n\nfunction call_it(items::Vector{Int})\n    return add_two(items...)\nend\n")
            @test code == 0 && contains(answer, "\"errors\": []")
            code, answer = send("delete", "deleted", "add_two(Any, Any)", "--all")
            @test code == 0 && !contains(answer, "\"errors\": []")
        end
    end
end

# ListCallOfOtherType
#
# A call such as `Crate{String}(items...)`, with a list whose count only the run knows, selects by the type in the braces when a constructor takes any number of
# values (fault 150):
#
# - with only `Crate{Int}(items...)`, the call `Crate{String}(items...)` throws a `MethodError`;
# - with one such constructor for `Int` and one for `String`, each call runs the constructor of the written type.

@testset "the types in the braces of a constructor select also in a call with a list" begin
    program = """
        struct Crate{T}
            value::T
            count::Int
        end

        struct Shelf{T}
            value::T
            count::Int
        end

        function get_open(value)::Any
            return value
        end

        function Crate{Int}(items...)
            return Crate(0, length(items))
        end

        function Shelf{Int}(items...)
            return Shelf(0, length(items))
        end

        function Shelf{String}(items...)
            return Shelf("none", length(items))
        end

        function throws_method_error(items)
            try
                Crate{String}(items...)
            catch e
                return e isa MethodError
            end
            return false
        end

        function test_written_type()
            return Crate{Int}(get_open((1, 2, 3))...).count == 3
        end

        function test_other_type()
            return throws_method_error(get_open((1, 2, 3)))
        end

        function test_vector()
            return throws_method_error([1, 2, 3])
        end

        function test_two_types()
            return Shelf{Int}(get_open((1, 2, 3))...).value == 0 && Shelf{String}(get_open((1, 2, 3))...).value == "none"
        end

        function run_other_type()
            println(throws_method_error([1, 2, 3]))
        end
        """
    with_case("ListCallOfOtherType") do send, folder
        code, answer = send("set", "main", "--all"; input = program)
        @test code == 0 && contains(answer, "\"errors\": []")
        _, answer = send("test", "main", "--all")
        for name in ("test_written_type()", "test_other_type()", "test_vector()", "test_two_types()")
            @testset "$name" begin
                @test !contains(answer, "{\"test\": \"$name\"")
            end
        end
        @testset "an executable" begin
            file = joinpath(folder, "other")
            code, _ = send("build", "main", "run_other_type()", file)
            @test code == 0 && read(ignorestatus(`$file`), String) == "true\n"
        end
    end
end

# ListCallOfValue
#
# In a program of a store, a call of a value with a list, such as `f(items...)` where `f` is an argument, runs (fault 135). A program from a text without a store
# takes another way through the compiler, so this test needs a server.

@testset "a program in a store calls a value with the elements of a list" begin
    start = "function pass_pair(first, second)\n    return first * 10 + second\nend\n\n"
    # The last two have a list whose count only the run knows. An error that names this case is right too.
    cases = [
        "a tuple with a known count" => "function call(f, items::Tuple{Int,Int})\n    return f(items...)\nend\n\nfunction test_call()\n    return call(pass_pair, (1, 2)) == 12\nend\n",
        "a written tuple" => "function call(f)\n    return f((1, 2)...)\nend\n\nfunction test_call()\n    return call(pass_pair) == 12\nend\n",
        "a closure" => "function test_call()\n    add = (a, b) -> a * 10 + b\n    return add((1, 2)...) == 12\nend\n",
        "an array" => "function call(f, items::Vector{Int})\n    return f(items...)\nend\n\nfunction test_call()\n    return call(pass_pair, [1, 2]) == 12\nend\n",
        "an open list" => "function call(f, items)::Any\n    return f(items...)\nend\n\nfunction test_call()\n    return call(pass_pair, [1, 2]) == 12\nend\n",
    ]
    with_case("ListCallOfValue") do send, _
        for (index, (name, text)) in enumerate(cases)
            @testset "$name" begin
                branch = "case-$index"
                send("branch", branch, "main")
                code, answer = send("set", branch, "--all"; input = start * text)
                @test code == 0 && !contains(answer, "a fault in the server")
                if contains(answer, "\"errors\": []")
                    _, answer = send("test", branch)
                    @test contains(answer, "\"passed\": 1")
                else
                    @test index > 3 && contains(answer, "with a list whose count only the run knows is not in the language yet")
                end
            end
        end
    end
end

# ListCallWithKeyword
#
# A call has a list whose count only the run knows, and a keyword: `draw(items...; size = 7)`. One method of the function has the keyword. Another method has no such
# keyword, and it has a default value or takes each number of values. The values select the method, as in Julia (fault 152).

@testset "a call with a list and a keyword that not each method has" begin
    first_method = "function draw(x::Int, others...; size = 1)\n    return size + length(others)\nend\n\n"
    others = ["a default value" => "function draw(text::String = \"a\")\n    return 0\nend\n\n", "each number of values" => "function draw(texts::String...)\n    return 0\nend\n\n"]
    uses = """
        function test_known_count()
            return draw(1, 2; size = 7) == 8
        end

        function test_no_keyword()
            return draw([1, 2]...) == 2
        end

        function test_list_and_keyword()
            return draw([1, 2]...; size = 7) == 8
        end

        function run_draw()
            println(draw([1, 2]...; size = 7))
        end
        """
    with_case("ListCallWithKeyword") do send, folder
        for (place, (name, method)) in enumerate(others)
            @testset "$name" begin
                branch = "edit-$place"
                send("branch", branch, "main")
                code, answer = send("set", branch, "--all"; input = first_method * method * uses)
                @test code == 0 && contains(answer, "\"errors\": []") && !contains(answer, "a fault in the server")
                _, answer = send("test", branch, "--all")
                @test contains(answer, "\"passed\": 3")
                file = joinpath(folder, branch)
                code, _ = send("build", branch, "run_draw()", file)
                @test code == 0 && read(ignorestatus(`$file`), String) == "8\n"
            end
        end
    end
end

# InvokeSelectsByType
#
# The types in the braces of `invoke` and `hasmethod` select, and not the values (faults 145 and 146):
#
# - `invoke(f, Tuple{Val, Int}, Val(:dark), 1)` calls the method for `::Val`, also when `f` has one for `::Val{:dark}`. If it has only the special one, the call
#   throws a `MethodError`. With `typeof(x)` in the braces and a type in `x`, a method for `::DataType` or `::Type` wins against one for `::Type{Int}`;
# - `hasmethod(f, Tuple{typeof(x)})` with the value `Int` in `x` is `true` when `f` has a method for `::Type{T} where {T}` and one for `::Type{Int}`.
#
# For `invoke`, the test also takes an error of the edit that says that the form is not in the language yet. A wrong value fails.

@testset "the types in the braces select, and not the values" begin
    program = """
        function get_open(value)::Any
            return value
        end

        function get_color(theme::Val, size::Int)::String
            return "each"
        end

        function get_color(theme::Val{:dark}, size::Int)::String
            return "dark"
        end

        function get_line(theme::Val)::String
            return "each"
        end

        function get_line(theme::Val{:dark})::String
            return string("dark ", invoke(get_line, Tuple{Val}, theme))
        end

        function get_dark(theme::Val{:dark}, size::Int)::String
            return "dark"
        end

        function get_text(type::DataType, size::Int)::String
            return "data"
        end

        function get_text(type::Type{Int}, size::Int)::String
            return "Int"
        end

        function get_name(type::Type{T})::String where {T}
            return "each"
        end

        function get_name(type::Type{Int})::String
            return "Int"
        end

        function get_text_of_kind(type, size)
            return invoke(get_text, Tuple{typeof(type), typeof(size)}, type, size)
        end

        function has_name(type)
            return hasmethod(get_name, Tuple{typeof(type)})
        end

        function test_value()
            return invoke(get_color, Tuple{Val, Int}, Val(:dark), 1) == "each"
        end

        function test_special_calls_general()
            return get_line(Val(:dark)) == "dark each"
        end

        function test_no_method()
            try
                invoke(get_dark, Tuple{Val, Int}, Val(:dark), 1)
            catch e
                return e isa MethodError
            end
            return false
        end

        function test_type()
            return get_text_of_kind(get_open(Int), get_open(1)) == "data"
        end

        function test_question()
            return has_name(get_open(Int))
        end
        """
    with_case("InvokeSelectsByType") do send, _
        code, answer = send("set", "main", "--all"; input = program)
        @test code == 0
        for message in eachmatch(r"\"message\": \"([^\"]*)", answer)
            @test contains(message[1], "is not in the language yet")
        end
        _, answer = send("test", "main", "--all")
        for name in ("test_value()", "test_special_calls_general()", "test_no_method()", "test_type()")
            @testset "$name" begin
                @test !contains(answer, "{\"test\": \"$name\", \"outcome\"")
            end
        end
        @testset "test_question()" begin
            @test !contains(answer, "{\"test\": \"test_question()\"")
        end
    end
end

# InvokeWithRestOfTuple
#
# `invoke` runs a method whose argument is a tuple type with a `Vararg`, the value is a tuple literal, and only the run knows whether it fits: `invoke(count_all,
# Tuple{Tuple{Vararg{Int}}}, (value, 2))` with a `value` of an open type (fault 375). The result is the one of Julia, or an error of the edit that names the
# function. The forms that surely fit stand beside it.

const COUNT_METHODS = """
    function count_all(rest::Tuple{Vararg{Int}})::Int
        return length(rest)
    end

    function count_all(rest::Tuple{String,Vararg{Any}})::Int
        return 10 * length(rest)
    end

    function count_all(rest::Tuple{Symbol,Int})::Int
        return 100 * length(rest)
    end

    function count_all(rest)::Int
        return -1
    end

    """
const INVOKES = [
    ("Tuple{Vararg{Int}}", "(value, 2)", 2), ("Tuple{Int,Vararg{Int}}", "(value, 2)", 2), ("Tuple{Int,Vararg{Int}}", "(value,)", 1), ("Tuple{Vararg{Int}}", "(1, value)", 2), ("Tuple{Int,Int}", "(value, 2)", 2),
    # these forms work
    ("Tuple{Vararg{Int}}", "(1, 2)", 2), ("Tuple{String,Vararg{Int}}", "(\"a\", value)", 20), ("Tuple{Symbol,Int}", "(:a, value)", 200)]

@testset "an `invoke` with $type for $value" for (type, value, count) in INVOKES
    program = COUNT_METHODS * "function ask(value)::Int\n    return invoke(count_all, Tuple{$type}, $value)\nend\n\nfunction test_a()::Bool\n    return ask(1) == $count\nend\n"
    space = Module()
    include_string(space, program)
    @test Base.invokelatest(getglobal(space, :test_a))
    with_case("InvokeWithRestOfTuple") do send, _
        _, answer = send("set", "main", "--all"; input = program)
        @test !contains(answer, "a fault in the server")
        @test contains(answer, "\"passed\": 1") || contains(answer, "\"slot\": \"ask")
    end
end

# HasmethodWithVal
#
# `hasmethod` with a `Val` in the braces gives the result of Julia (faults 142 and 144):
#
# - `hasmethod(f, Tuple{Val{:dark}, typeof(size)})` with a `size` whose type only the run knows, also when no method of `f` needs a `Val`;
# - `hasmethod(f, Tuple{Val})` is `true` for `f(::Val{K}) where {K}`, because the method takes each `Val`.

@testset "hasmethod with a Val" begin
    program = """
        function get_open(value)::Any
            return value
        end

        function get_both(first, second)
            return "any"
        end

        function get_choice(::Val{K}, size::Int) where {K}
            return K
        end

        function get_name(::Val{K}) where {K}
            return K
        end

        function get_dark(::Val{:dark})
            return "dark"
        end

        function has_both(size)
            return hasmethod(get_both, Tuple{Val{:dark}, typeof(size)}) && hasmethod(get_both, Tuple{typeof(size), Val{3}})
        end

        function has_choice(size)
            return hasmethod(get_choice, Tuple{Val{:dark}, typeof(size)})
        end

        function has_each(size)
            return hasmethod(get_choice, Tuple{Val, typeof(size)})
        end

        function test_value_beside_open()
            return has_both(get_open(1)) && has_both(get_open("s"))
        end

        function test_value_of_parameter()
            return has_choice(get_open(1)) && !has_choice(get_open("s"))
        end

        function test_each_beside_open()
            return has_each(get_open(1)) && !has_each(get_open("s"))
        end

        function test_each()
            return hasmethod(get_name, Tuple{Val}) && !hasmethod(get_dark, Tuple{Val})
        end

        function run_choice()
            println(has_choice(get_open(1)), " ", has_choice(get_open("s")))
        end
        """
    with_case("HasmethodWithVal") do send, folder
        code, answer = send("set", "main", "--all"; input = program)
        @test code == 0 && contains(answer, "\"errors\": []")
        _, answer = send("test", "main", "--all")
        for name in ("test_value_beside_open()", "test_value_of_parameter()", "test_each_beside_open()", "test_each()")
            @testset "$name" begin
                @test !contains(answer, "{\"test\": \"$name\"")
            end
        end
        @testset "an executable" begin
            file = joinpath(folder, "choice")
            code, _ = send("build", "main", "run_choice()", file)
            @test code == 0 && read(ignorestatus(`$file`), String) == "true false\n"
        end
    end
end

# KeywordOfAnotherMethod
#
# A call gives a keyword and has a value of an abstract type. The two methods that the call can select do not have the keyword, and a third method of the function
# has it. A message names the cause, or the run throws a `MethodError` as Julia does. A test that is blocked by an error that no list has is a fault (fault 67).

@testset "a call gives a keyword that only another method has, and $name" for (name, call, function_text) in (
        ("the test calls it", "describe(open_shape(Square(1)); scale = 4)", ""),
        ("the value is of the first method", "describe(open_shape(Circle(1)); scale = 4)", ""),
        ("a function calls it", "call_it(Square(1))", "function call_it(shape::Shape)\n    return describe(shape; scale = 4)\nend\n"))
    with_case("KeywordOfAnotherMethod") do send, _
        code, answer = send("set", "main", "--all"; input = """
            abstract type Shape end

            struct Circle <: Shape
                size::Int
            end

            struct Square <: Shape
                size::Int
            end

            function open_shape(shape)::Shape
                return shape
            end

            function describe(shape::Circle)
                return "circle"
            end

            function describe(value, size::Int = 1)
                return "value"
            end

            function describe(text::String, size::Int = 1; scale::Int = 3)
                return "text"
            end

            """ * function_text * """

            function test_call()
                return $call == "value"
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        has_message = !contains(answer, "\"errors\": []")
        is_blocked = !contains(tests, "\"blocked\": []")
        # A blocked test has a message that names the cause. A test that runs stops with a `MethodError`.
        @test has_message == is_blocked
        @test contains(answer, "has no keyword scale") || contains(tests, "MethodError")
    end
end

# KeywordOfTypeParameter
#
# A constructor with types in braces takes each number of values, and the type of a keyword is its type parameter: `Crate{T}(items...; more::T = 1) where {T}`. A
# call has a value whose type only the run knows, and leaves the keyword out (fault 151). The result is the one of Julia.

@testset "a keyword of a constructor has the type parameter as its type" begin
    program = """
        struct Crate{T}
            value::T
            count::Int
        end

        function get_open(value)::Any
            return value
        end

        function Crate{T}(items...; more::T = 1) where {T}
            return Crate(more, length(items) + 10)
        end

        function test_with_keyword()
            return Crate{Int}(get_open(1); more = 2).value == 2
        end

        function test_open_value()
            return Crate{Int}(get_open(1)).count == 11
        end

        function run_open_value()
            println(Crate{Int}(get_open(1)).count)
        end
        """
    with_case("KeywordOfTypeParameter") do send, folder
        code, answer = send("set", "main", "--all"; input = program)
        @test code == 0 && contains(answer, "\"errors\": []") && !contains(answer, "a fault in the server")
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 2")
        @testset "an executable" begin
            file = joinpath(folder, "crate")
            code, _ = send("build", "main", "run_open_value()", file)
            @test code == 0 && read(ignorestatus(`$file`), String) == "11\n"
        end
    end
end

# WrongDefaultOfKeyword
#
# The default value of a keyword has a wrong type for the exact code of one call: `x` is a `Box`, and the keyword needs an `Int`. The edit gives an error, or the
# test stops with a message. A blocked test without a message is a fault (fault 56).

@testset "a wrong default value of a keyword gives an error or a stop for the exact code of a call, with $name" for (name, signature, call) in
    (("one keyword", "scale(x::T; factor::Int = x)", "scale(Box(1))"), ("a keyword of the call", "scale(x::T; name::Int = 1, factor::Int = x)", "scale(Box(1); name = 2)"))
    with_case("WrongDefaultOfKeyword") do send, _
        code, answer = send("set", "main"; input = """
            struct Box
                size::Int
            end

            function $signature where {T}
                return 1
            end

            function test_scale()
                $call
                return true
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        @test contains(answer, "the keyword factor needs Int, x gives Box") || contains(tests, "\"outcome\": \"stopped\"")
    end
end

# A `Vector{Int}` in a variable of the type `Vector{String}` would make the run read its numbers as texts.
@testset "a wrong default value of a keyword never gets into a variable of another type, with $name" for (name, signature, body, call) in
    (("an array of texts", "scale(x::T; y::Vector{T} = [1])", "ncodeunits(y[1])", "scale(\"a\") == 1"), ("the text of an array", "scale(x::T; y::Vector{T} = [1])", "string(y)", "scale(\"a\") == \"[1]\""),
     ("another keyword in the call", "scale(x::T; k::Int = 1, y::Vector{T} = [1])", "ncodeunits(y[1])", "scale(\"a\"; k = 2) == 1"),
     ("a value of the type parameter", "scale(x::T; y::T = 1)", "y", "scale(\"a\") == 1"))
    with_case("WrongDefaultOfKeyword") do send, _
        code, answer = send("set", "main"; input = """
            function $signature where {T}
                return $body
            end

            function test_scale()
                return $call
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        @test !contains(tests, "\"outcome\": \"crashed\"") && !contains(tests, "a fault in the server")
        @test contains(answer, "the keyword y needs") || contains(tests, "\"outcome\": \"stopped\"")
    end
end

# KeywordClosureWithDefault
#
# A call gives a closure to a keyword and leaves out a default value before the `;`: `f(4; c = x -> x + 9)` for `f(a::Int, b::Int = 1; c = 2)`. The program has no
# error, with and without a written result type (fault 60).

@testset "a closure as the value of a keyword needs no default value of the call, with $name" for (name, method, call, result) in
    (("each default value given", "f(a::Int, b::Int = 1; c = 2)", "f(4, 1; c = x -> x + 9)", "1 13"),
     ("a default value left out", "f(a::Int, b::Int = 1; c = 2)", "f(4; c = x -> x + 9)", "1 13"),
     ("written result types", "f(a::Int, b::Int = 1; c = 2)::String", "f(4; c = x -> x + 9)", "1 13"),
     ("a keyword without a default value", "f(a::Int, b::Int = 1; c)", "f(4; c = x -> x + 9)", "1 13"),
     ("a variable that holds the closure", "f(a::Int, b::Int = 1; c = 2)", "f(4; c = add)", "1 13"))
    with_case("KeywordClosureWithDefault") do send, _
        code, answer = send("set", "main"; input = """
            function $method
                return string(b, " ", c(a))
            end

            function run_call()::String
                add = x -> x + 9
                return $call
            end

            function test_call()
                return run_call() == "$result"
            end
            """)
        @test code == 0
        @test !contains(answer, "written result type")
        _, tests = send("test", "main", "--all")
        @test contains(tests, "\"passed\": 1")
    end
end

# DefaultValueWithOpenField
#
# An open use in the default value of an argument or of a keyword. After a new name of the field, a test stops in this use, and the answer counts this test:
#
#     function read_size(item, size = item.size)
#         return size
#     end
#
#     giulia rename main Label.size height
#     … "open_uses": [{"field": "Label.size", "definitions": [{"slot": "read_size(Any, Any)", "lines": ["…"], "tests": 1}]}] …
#
# Such a definition comes before those without a test. A default value that does not throw, as with `hasfield`, has its tests too.

@testset "an open use in a default value has the number of its tests" begin
    program(definition, call) = """
        struct Label
            size::Int
        end
        struct Icon
            size::Int
        end
        function make_label()::Any
            return Label(3)
        end
        $definition
        function test_size()
            return $call == 3
        end
        """
    cases = (
        "in the body" => ("function read_size(item)\n    return item.size\nend", "read_size(make_label())"),
        "an argument" => ("function read_size(item, size = item.size)\n    return size\nend", "read_size(make_label())"),
        "a keyword" => ("function read_size(item; size = item.size)\n    return size\nend", "read_size(make_label())"),
        "an argument with a function around the call" => ("function read_size(item, size = item.size)\n    return size\nend\nfunction read(item)\n    return read_size(item)\nend", "read(make_label())"),
    )
    with_case("DefaultValueWithOpenField") do send, _
        for (index, (what, (definition, call))) in enumerate(cases)
            @testset "$what" begin
                send("branch", "case-$index", "main")
                @test contains(send("set", "case-$index"; input = program(definition, call))[2], "\"passed\": 1")
                answer = send("rename", "case-$index", "Label.size", "height")[2]
                @test contains(answer, "a value of Label has no field size")
                @test match(r"\"slot\": \"read_size[^}]*\"tests\": (\d+)", answer)[1] == "1"
            end
        end
    end
end

# TwoTupleMethodsWithParameter
#
# A function has two methods with a type parameter, one with an argument of the type `Tuple` and one with another tuple type there. The edit is kept.

make_methods(first, second) = """
    function count_parts(name::T, parts::$first) where {T}
        return 1
    end

    function count_parts(name::T, parts::$second) where {T}
        return 2
    end
    """

@testset "two methods with a type parameter can have two tuple types" begin
    with_case("TwoTupleMethodsWithParameter") do send, _
        for (index, (first, second)) in enumerate([("Tuple", "Tuple{Int,Int}"), ("Tuple", "Tuple{Vararg{Int}}"), ("Tuple", "Int"), ("Tuple", "NamedTuple")])
            send("branch", "work$index", "main")
            code, answer = send("set", "work$index"; input = make_methods(first, second))
            @test !contains(answer, "a fault in the server")
            @test code == 0
            _, answer = send("show", "work$index")
            @test count("function count_parts", answer) == 2
        end
    end
end

# FunctionValueWithOpenBraces
#
# A call of a function that is a value, such as `call(f, value)`, selects a method whose type has a limit in its braces, as the call by the name does:
#
#     function size_of(box::Box{<:Real})
#         return 2
#     end
#     call(size_of, Box(1.5))        # 2
#
# `Vector{<:Real}`, `Box{<:Box}`, `Union{Int,Box{<:Real}}` and `Box{T}` are the other types. The test also takes a stop of the run with "is not in the language yet",
# which no `catch` takes. A `MethodError` is wrong.

@testset "a call of a function that is a value selects a method with a limit in its braces, or stops the run" begin
    program = """
        struct Box{T}
            value::T
        end

        function call(action, value)
            return action(value)
        end

        function size_of(box::Box{<:Real})
            return 2
        end

        function size_of(text::String)
            return 1
        end

        function count_of(numbers::Vector{<:Real})
            return 1
        end

        function count_of(text::String)
            return 1
        end

        function is_inner(box::Union{Int,Box{<:Box}})
            return true
        end

        function is_inner(text::String)
            return false
        end

        # Whether the call throws a `MethodError`.
        function is_refused(action, value)
            try
                call(action, value)
            catch problem
                return problem isa MethodError
            end
            return false
        end

        function test_known()
            return size_of(Box(1.5)) == 2 && count_of([1.5]) == 1 && is_inner(Box(Box(1)))
        end

        function test_box()
            return !is_refused(size_of, Box(1.5))
        end

        function test_array()
            return !is_refused(count_of, [1.5])
        end

        function test_inner()
            return !is_refused(is_inner, Box(Box(1)))
        end

        function test_right()
            return is_refused(size_of, Box("a")) && is_refused(count_of, ["a"]) && call(size_of, "a") == 1
        end
        """
    with_case("FunctionValueWithOpenBraces") do send, _
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "\"line\"")) == (0, false)
        _, answer = send("test", "main", "--all")
        @test !contains(answer, "a fault in the server")
        for test in ("known", "box", "array", "inner", "right")
            @test (test, contains(answer, "\"test\": \"test_$(test)()\", \"outcome\": \"failed\"")) == (test, false)
        end
    end
end

# FunctionValueWithTypeParameter
#
# A program calls a method with a type parameter only as a value, here by `apply(count_down, size)`, and the method has an error: it calls itself without a written
# result type, or it calls a method with an error. The answer of `set` or of the test names this error, and gives no fault of the server (fault 177). A new branch
# and a new server matter here, because a branch with older answers can give the right cause for the same program.

@testset "an error in a method with a type parameter that is called as a value" begin
    program(head, call, result) = """
        function apply(action, x)
            return action(x)
        end
        struct Holder
            action::Any
        end
        function fail(size)
            return missing_number
        end
        function count_down$head
            if size < 1
                return 1
            end
            return $result
        end
        function go(size::Int)::Int
            value = $call
            return 1
        end
        function test_go()
            return go(3) == 1
        end
        """
    small_edit = "function other()\n    return 1\nend\n"
    read_count(answer) = parse(Int, match(r"\"blocked_count\": (\d+)", answer)[1])
    for head in ("(size)", "(size::T) where {T}"), call in ("count_down(size)", "apply(count_down, size)", "Holder(count_down).action(size)")
        @testset "count_down$head, $call, $result" for (result, message) in ("count_down(size - 1)" => "calls itself and has no written result type", "fail(size)" => "missing_number")
            with_case("FunctionValueWithTypeParameter") do send, _
                answer = send("set", "main", "--all"; input = program(head, call, result))[2]
                @test contains(answer, message)
                send("branch", "other", "main")
                for branch in ("main", "other")
                    tests = send("test", branch, "--all")[2]
                    @test contains(tests, "test_go()") && contains(tests, "error_in")
                    @test !contains(tests, "a fault in the server")
                end
                @test read_count(send("set", "other", "--all"; input = small_edit)[2]) == read_count(answer)
            end
        end
    end
end

close_case_server()
