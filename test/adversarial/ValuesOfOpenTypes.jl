# Values whose type only the run knows, beside values with known types.
#
# The cases share one server, and each one has the branches of its commands for itself.

load_helpers("CaseServer")

# KnownArrayBesideOpenType
#
# A call with an argument of an open type takes a value with known types for an argument of a type with a free type parameter, such as `Vector`, `Vector{<:Real}` or
# `Pair{Int}`, as stock Julia does. A `MethodError` is wrong, because a `catch` takes it.

@testset "a call with an open type and an array reaches the method with the type Vector" begin
    program = """
        struct Pair{K,V}
            key::K
            value::V
        end

        function open_value(value)::Any
            return value
        end

        function count_values(values::Vector, more::Int)
            return more + 2
        end

        function count_numbers(values::Vector{<:Real}, more::Int)
            return more + 2
        end

        function get_key(pair::Pair{Int}, more::Int)
            return pair.key + more
        end

        function test_known()
            return count_values([1, 2], 1) == 3
        end

        function test_array()
            return count_values([1, 2], open_value(1)) == 3
        end

        function test_array_with_limit()
            return count_numbers([1, 2], open_value(1)) == 3
        end

        function test_struct()
            return get_key(Pair(1, "a"), open_value(1)) == 2
        end
        """
    with_case("KnownArrayBesideOpenType") do send, _
        code, answer = send("set", "main"; input = program)
        @test !contains(answer, "\"line\"")
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 4")
        @test !contains(answer, "MethodError")
    end
end

# KnownTupleBesideOpenType
#
# A call with an argument of an open type takes a tuple with known parts for an argument of the type `Tuple`, as stock Julia does. A `MethodError` is wrong, because
# a `catch` takes it.

@testset "a call with an open type and a tuple with known parts reaches the method with the type Tuple" begin
    program = """
        abstract type Shape end

        struct Box <: Shape
            width::Int
        end

        struct Dot <: Shape
        end

        function find_shape(width::Int)::Shape
            if width > 0
                return Box(width)
            end
            return Dot()
        end

        function open_steps(steps)::Tuple
            return steps
        end

        function count_parts(steps::Tuple, others::Tuple)
            return length(steps) + length(others)
        end

        function count_parts(shape::Shape, others::Tuple)
            return length(others)
        end

        function test_open_first()
            return count_parts(open_steps((1, 2)), (3,)) == 3
        end

        function test_open_second()
            return count_parts((1, 2), open_steps((3,))) == 3
        end

        function test_shape()
            return count_parts(find_shape(1), (1, "a")) == 2
        end

        function test_both_open()
            return count_parts(open_steps((1, 2)), open_steps((3,))) == 3
        end
        """
    with_case("KnownTupleBesideOpenType") do send, _
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "\"line\"")) == (0, false)
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 4")
        @test !contains(answer, "MethodError")
    end
end

# MethodErrorBesideUnion
#
# Two methods fit an open value and neither accepts fewer types, such as `Union{Int,Nothing}` and `Integer`. Stock Julia finds a winner for such a pair and calls it.
# Giulia has no winner, so the known call `get_kind(1)` is an error. The open call must end the run in a way that no `catch` takes: a `MethodError` would let the
# program go on with another result than in Julia. The pair of `add_part` has no winner in Julia either, so its `MethodError` is right.

@testset "a catch takes no MethodError where stock Julia finds a winner between a union and another type" begin
    program = """
        abstract type Shape end

        struct Circle <: Shape
            size::Int
        end

        function open_value(value)::Any
            return value
        end

        function get_kind(value::Union{Int,Nothing})
            return 1
        end

        function get_kind(value::Integer)
            return 2
        end

        function get_form(value::Union{Circle,Nothing})
            return 1
        end

        function get_form(value::Shape)
            return 2
        end

        function add_part(first::Int, second)
            return 1
        end

        function add_part(first, second::Int)
            return 2
        end

        function test_number()
            result = 0
            try
                result = get_kind(open_value(1))::Int
            catch
                result = 3
            end
            return result == 1
        end

        function test_struct()
            result = 0
            try
                result = get_form(open_value(Circle(1)))::Int
            catch
                result = 3
            end
            return result == 1
        end

        function test_no_winner()
            result = 0
            try
                result = add_part(open_value(1), open_value(1))::Int
            catch e
                e isa MethodError || rethrow()
                result = 3
            end
            return result == 3
        end
        """
    with_case("MethodErrorBesideUnion") do send, _
        code, answer = send("set", "main"; input = program)
        @test code == 0
        _, answer = send("test", "main", "--all")
        for test in ("test_number", "test_struct")
            @test (test, contains(answer, "\"test\": \"$(test)()\", \"outcome\": \"failed\"")) == (test, false)
        end
        @test !contains(answer, "\"test\": \"test_no_winner()\"")
    end
end

# TypeOfTupleStopsTheRun
#
# `typeof(value)` for a tuple in a value of an open type gives the type of stock Julia, or it ends the run in a way that no `catch` takes. An exception for a limit
# of the language would let the program go on with a wrong value.

@testset "no catch takes the stop at the type of a tuple" begin
    program = """
        function hide(value)::Any
            return value
        end

        function name_type(value)
            try
                return string(typeof(value))
            catch
                return "no type"
            end
        end

        function test_type()
            return name_type(hide((1, 2))) != "no type"
        end
        """
    with_case("TypeOfTupleStopsTheRun") do send, _
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "\"line\"")) == (0, false)
        _, answer = send("test", "main", "--all")
        @test !contains(answer, "\"outcome\": \"failed\"")
    end
end

# TypeOfTypeParameter
#
# In the code for a value whose type only the run knows, a type parameter `T` that stands for `Type` is no `DataType`: `T isa DataType` is `false`, and a method for
# `::DataType` does not take it, because `Type` is a `UnionAll` (fault 139). The test also takes the stop "the type Type as a value is not in the language yet".

@testset "a type parameter that stands for Type is no DataType" begin
    program = """
        struct Tag{T}
            number::Int
        end

        function get_open(value)::Any
            return value
        end

        function is_data_type(tag::Tag{T}) where {T}
            return T isa DataType
        end

        function is_abstract(tag::Tag{T}) where {T}
            return isabstracttype(T)
        end

        function test_data_type()
            return !is_data_type(get_open(Tag{Type}(1)))
        end

        function test_abstract()
            return is_abstract(get_open(Tag{Type}(1)))
        end

        function test_other_types()
            return is_data_type(get_open(Tag{Int}(1))) && !is_data_type(get_open(Tag{Vector}(1))) && is_abstract(get_open(Tag{Any}(1)))
        end
        """
    with_case("TypeOfTypeParameter") do send, _
        code, answer = send("set", "main", "--all"; input = program)
        @test code == 0 && contains(answer, "\"errors\": []")
        _, answer = send("test", "main", "--all")
        for name in ("test_data_type()", "test_abstract()")
            @test !contains(answer, "{\"test\": \"$name\", \"outcome\": \"failed\"")
        end
        @test !contains(answer, "{\"test\": \"test_other_types()\"")
    end
end

# LoopOverEmptyTuple
#
# A loop `for x in v` with `v::Tuple{Vararg{T}}`, `v::Tuple` or a value without a type runs zero times for `()`, as in stock Julia. The message "`()` has no part, so
# this loop never runs" is only for a person who writes `for x in ()`.

@testset "a loop over a tuple without a part runs zero times" begin
    program = """
        function count_parts(values::Tuple{Vararg{T}}) where {T}
            count = 0
            for value in values
                count = count + 1
            end
            return count
        end

        function count_numbers(values::Tuple{Vararg{Int}})
            count = 0
            for value in values
                count = count + value
            end
            return count
        end

        function test_two()
            return count_parts((1, 2)) == 2 && count_numbers((1, 2)) == 3
        end

        function test_numbers()
            return count_numbers(()) == 0
        end

        function test_empty()
            return count_parts(()) == 0
        end
        """
    with_case("LoopOverEmptyTuple") do send, _
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "\"line\"")) == (0, false)
        _, answer = send("test", "main", "--all")
        @test !contains(answer, "this loop never runs")
        @test contains(answer, "\"passed\": 3")
    end
end

# ArrayTypeAsFunction
#
# `T(1)` with an array type for `T` throws a `MethodError`, as stock Julia does, and makes no array.

@testset "a call of a type parameter with a number throws a MethodError when the type is that of an array" begin
    program = """
        function make_one(value::T) where {T}
            made = Any[]
            try
                push!(made, T(1))
            catch exception
                push!(made, exception isa MethodError)
            end
            return made[1]
        end

        function test_number()
            return make_one(2.5) === 1.0
        end

        function test_array()
            return make_one([5, 6]) === true
        end

        function test_array_of_texts()
            return make_one(["a"]) === true
        end
        """
    with_case("ArrayTypeAsFunction") do send, _
        send("set", "main"; input = program)
        code, answer = send("test", "main")
        @test (code, contains(answer, "\"passed\": 3")) == (0, true)
    end
end

# CallWithoutBraces
#
# The call `Box(value)` without braces shows its value to the facts of a method, as `Box{Counter}(value)` does. A method that changes the value through the box is no
# method that only reads it.

@testset "a call of a struct with type parameters and without braces gives its values to the facts" begin
    # `Box(counter)` holds `counter`, as `Box{Counter}(counter)` does.
    program = """
        struct Box{T}
            value::T
        end

        mutable struct Holder{T}
            value::T
        end

        mutable struct Counter
            count::Int
        end

        function is_ready(counter::Counter)
            box = Box(counter)
            box.value.count = box.value.count + 1
            return true
        end

        function get_count(counter::Counter)
            requires(is_ready(counter))
            return counter.count
        end

        function test_condition()
            return get_count(Counter(0)) == 0
        end
        """
    make_method(word, body) = "function find(counter::Counter, other::Counter)\n    keeps($word)\n$(join("    " .* body, '\n'))\nend\n"
    steps = [("reads_only", ["box = Box(counter)", "box.value.count = 5", "return 1"]),
             ("reads_only", ["box = Holder(counter)", "box.value.count = 5", "return 1"]),
             ("reads_only", ["boxes = [Box(counter)]", "boxes[1].value.count = 5", "return 1"]),
             ("makes_nothing", ["box = Holder(1)", "return box.value"]),
             ("fresh_result", ["box = Box(counter)", "return box.value"])]
    with_case("CallWithoutBraces") do send, _
        _, answer = send("set", "main"; input = program)
        # The condition changes the counter, so the compiler refuses it. A program that it takes gives the same result at each safety level.
        @test contains(answer, "keeps `reads_only` of `condition`")
        @test first(send("test", "main", "--safety", "0")) == first(send("test", "main", "--safety", "2"))
        for (word, body) in steps
            braces = replace.(body, "Box(counter)" => "Box{Counter}(counter)", "Holder(counter)" => "Holder{Counter}(counter)", "Holder(1)" => "Holder{Int}(1)")
            for text in (braces, body)
                _, answer = send("set", "main"; input = make_method(word, text))
                @test (text, contains(answer, "`find(Counter, Counter)` keeps `$word`")) == (text, true)
            end
        end
    end
end

# EqualKeysWithTypeParameter
#
# An own `==` with a type parameter or with an error in it, and `isequal` or `hash` with a value of an open type. Both ask for the `==` of the value. An edit with
# such a program is kept, and an error or a stop concerns only the tests that need the `==`:
#
# - `isequal(a, b)` keeps the edit, and an error in the own `==` has its message;
# - `hash(a)` stops no other test of the branch.

const BOX_WITH_EQUALITY = """
    struct Box{T}
        value::T
    end

    function Base.:(==)(a::Box{T}, b::Box{T}) where {T}
        return a.value == b.value
    end
    """

@testset "isequal with an open value beside an own == with a type parameter keeps the edit" begin
    question = """

        function is_same_key(a, b)
            return isequal(a, b)
        end

        function test_numbers()
            return is_same_key(1, 1)
        end
        """
    with_case("EqualKeysWithTypeParameter") do send, _
        send("branch", "second", "main")
        # One edit with both parts.
        _, answer = send("set", "main"; input = BOX_WITH_EQUALITY * question)
        @test !contains(answer, "a fault in the server")
        _, answer = send("show", "main")
        @test contains(answer, "isequal(a, b)")
        # The equality comes with a second edit, after the program ran.
        send("set", "second"; input = question)
        _, answer = send("test", "second", "--all")
        @test contains(answer, "\"passed\": 1")
        _, answer = send("set", "second"; input = BOX_WITH_EQUALITY)
        @test !contains(answer, "a fault in the server")
        _, answer = send("show", "second")
        @test contains(answer, "struct Box{T}")
    end
end

@testset "hash with an open value beside an own == with a type parameter stops no other test" begin
    question = """

        function get_hash(a)
            return hash(a)
        end

        function test_hash()
            return get_hash(1) == get_hash(1.0)
        end

        function test_sum()
            return 1 + 1 == 2
        end
        """
    with_case("EqualKeysWithTypeParameter") do send, _
        send("set", "main"; input = BOX_WITH_EQUALITY * question)
        _, answer = send("test", "main", "--all")
        @test !contains(answer, "a fault in the server")
        # `test_sum` has no hash. `test_hash` can be blocked by a message at `hash(a)`.
        @test contains(answer, "\"passed\": 1") || contains(answer, "\"passed\": 2")
    end
end

@testset "isequal with an open value beside an own == with an error keeps the edit" begin
    program = """
        struct Name
            text::String
        end

        function Base.:(==)(a::Name, b::Name)
            return a.txt == b.text
        end

        function is_same_key(a, b)
            return isequal(a, b)
        end
        """
    with_case("EqualKeysWithTypeParameter") do send, _
        _, answer = send("set", "main"; input = program)
        @test !contains(answer, "a fault in the server")
        # The message names the field, and the program has the edit.
        @test contains(answer, "Name has no field txt")
        _, answer = send("show", "main")
        @test contains(answer, "a.txt == b.text")
    end
end

@testset "after an isequal with an open value left the program, an own == with an error keeps the edit" begin
    # The branch keeps the check of `isequal(Any, Any)`, also for a program without an `isequal`.
    with_key = """
        function is_same(a, b)
            return isequal(a, b)
        end
        """
    without_key = """
        function is_same(a, b)
            return true
        end
        """
    equality = """
        function Base.:(==)(a::Missing, b::Missing)
            return true
        end
        """
    with_case("EqualKeysWithTypeParameter") do send, _
        send("set", "main"; input = with_key)
        send("set", "main"; input = without_key)
        _, answer = send("set", "main"; input = equality)
        @test !contains(answer, "a fault in the server")
        @test contains(answer, "there is no type Missing")
    end
end

# NamedTupleOfGeneralCode
#
# A general code makes a tuple with names whose part has the type `Tuple{Item,T}`. `===`, `isa` and the text of the value are those of stock Julia, or the message
# says that the language does not have the type yet (fault 73). A value that forgets the type of its part is wrong.

@testset "a general code makes a tuple with names whose part has the type of an open tuple, and asks for $name" for (name, argument, part, value, question) in (
        ("the same value", "x::T", "Tuple{Item,T}", "x", "held[1] === (a = (Small(2), value), b = 1)"),
        ("another type", "x::T", "Tuple{Item,T}", "x", "open_it(held[1]) isa @NamedTuple{a::Tuple{Small,T}, b::Int}"),
        ("the text", "x::T", "Tuple{Item,T}", "x", "string(held[1]) == \"(a = (Small(2), 1), b = 1)\""),
        ("the same value, when only the run knows that `T` is open", "x::Vector{T}", "Tuple{Small,T}", "x[1]", "held[1] === (a = (Small(2), value), b = 1)"))
    with_case("NamedTupleOfGeneralCode") do send, _
        code, answer = send("set", "main", "--all"; input = """
            abstract type Item end

            struct Small <: Item
                size::Int
            end

            function open_it(x)::Any
                return x
            end

            function hold($argument) where {T}
                value = $value
                held = Vector{@NamedTuple{a::$part, b::Int}}(undef, 1)
                held[1] = (a = (Small(2), value), b = 1)
                return $question
            end

            function test_open()
                return !hold(open_it($(argument == "x::T" ? "1" : "Any[1]")))
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        # The answer of stock Julia, or the message that the language does not have the type yet.
        @test contains(tests, "\"passed\": 1") || contains(answer * tests, "is not in the language yet")
    end
end

# EmptyTupleOfOpenCall
#
# When the run selects the code of a call, a result without bytes keeps its value and its type: `call_it(() -> ()) === ()` (fault 110). The call is one of a closure,
# of a function as a value, of a method that a value of an open type selects, of a field with a function, or of a task. The results are `()`, `(nothing,)`, `((),
# ())` and `(first = nothing,)`, and beside them a struct without fields and `nothing`.

const CALLS = [
    ("a closure", "call_it(() -> ())", "()"),
    ("a function as a value", "call_it(make_nothing_else)", "()"),
    ("a method that the run selects", "give(open_it(1))", "()"),
    ("another method of the same function", "give(open_it(\"text\"))", "(1, 2)"),
    ("a field with a function", "Holder(() -> ()).action()", "()"),
    ("a tuple of empty tuples", "call_it(() -> ((), ()))", "((), ())"),
    ("a tuple with `nothing`", "call_it(() -> (nothing,))", "(nothing,)"),
    ("a tuple with names", "call_it(() -> (first = nothing,))", "(first = nothing,)"),
    ("a tuple with an empty tuple", "call_it(() -> ((), 1))", "((), 1)"),
    ("a struct without fields", "call_it(() -> Empty())", "Empty()"),
    ("a struct with an empty tuple", "call_it(() -> Box(()))", "Box(())"),
    ("a closure that the compiler knows", "(() -> ())()", "()"),
    ("a task", "run_it(() -> ())", "()")]

const PROGRAM = """
    struct Empty
    end

    struct Box{T}
        value::T
    end

    struct Holder
        action::Function
    end

    function open_it(value)::Any
        return value
    end

    function call_it(action)::Any
        return action()
    end

    function run_it(action)::Any
        task = Task(action)
        schedule(task)
        return fetch(task)
    end

    function make_nothing_else()
        return ()
    end

    function give(value::Int)
        return ()
    end

    function give(value::String)
        return (1, 2)
    end

    """

@testset "$kind of a value without parts from a call that the run selects" for (kind, make_check) in [
        ("`===`", (call, value) -> "open_it($call) === open_it($value)"),
        ("the text", (call, value) -> "string(open_it($call)) == string($value)"),
        ("the hash", (call, value) -> "hash(open_it($call)) == hash($value)")]
    with_case("EmptyTupleOfOpenCall") do send, _
        for (index, (name, call, value)) in enumerate(CALLS)
            branch = "case-$index"
            send("branch", branch, "main")
            code, answer = send("set", branch, "--all"; input = PROGRAM * "function test_it()\n    return $(make_check(call, value))\nend\n")
            @test (name, code, contains(answer, "a fault in the server")) == (name, 0, false)
            _, answer = send("test", branch, "--all")
            @test (name, contains(answer, "\"passed\": 1")) == (name, true)
        end
    end
end

# TypeOnlyInBraces
#
# An executable has a method of an open call only when the program can make a value for it. A struct that stands only in the braces of another type, such as `Point`
# in `Kind{Point}()`, counts here: `Vector{T}(undef, 1)` has elements of it, and `new{T}(size)` leaves a field without a write. The output of the file is the one of
# `giulia test`. A method that is so small that the code of the call copies it would hide a missing one, so `describe` has a loop.

const FORMS = [
    ("an element of an array without a write", "describe(make_list(kinds[1])[1])"),
    ("a loop over an array without a write", "describe_all(make_list(kinds[1]))"),
    ("a field without a write", "describe(getfield(make_cell(kinds[1]), :item))")]

@testset "$name with the type $type from the braces of another type" for (name, value) in FORMS, type in ("Point", "Mark")
    with_case("TypeOnlyInBraces") do send, folder
        code, answer = send("set", "main"; input = """
            struct Point
                x::Int
            end

            struct Mark
            end

            struct Kind{T}
            end

            mutable struct Cell{T}
                size::Int
                item::T

                function Cell{T}(size::Int) where {T}
                    return new{T}(size)
                end
            end

            function make_list(kind::Kind{T}) where {T}
                return Vector{T}(undef, 1)
            end

            function make_cell(kind::Kind{T}) where {T}
                return Cell{T}(1)
            end

            function describe(value)::String
                return "another"
            end

            function describe(value::$type)::String
                text = "$type"
                for index in 1:3
                    text = string(text, " ", index)
                end
                return text
            end

            function describe_all(values)::String
                text = ""
                for value in values
                    text = string(text, describe(value))
                end
                return text
            end

            function make_text()::String
                kinds = Any[Kind{$type}()]
                return $value
            end

            function test_text()
                return make_text() == "$type 1 2 3"
            end

            function main()
                println(make_text())
            end
            """)
        @test code == 0 && contains(answer, "\"errors\": []")
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 1")
        path = joinpath(folder, "file")
        @test first(send("build", "main", "main()", path)) == 0
        output, errors = IOBuffer(), IOBuffer()
        process = run(pipeline(ignorestatus(`$path`); stdout = output, stderr = errors))
        @test (process.exitcode, String(take!(output)), first(split(String(take!(errors)), "\n"))) == (0, "$type 1 2 3\n", "")
    end
end

close_case_server()
