# The state of a branch or of an instance after an edit, a new name or a merge.
#
# The cases share one server, and each one has the branches of its commands for itself.

load_helpers("CaseServer")

# ErrorAfterTypeParameter
#
# An edit takes the type parameter of a method with a default value away: `get_size(x::T, size::Int = 1) where {T}` becomes `get_size(x, size::Int = 1)`, and a
# caller leaves the value out. An error in the new default value, in a later edit, or in another method of the function gives its message, as in a new branch with
# the same text (fault 65).

@testset "a method with a default value loses its type parameter, and $name" for (name, edits) in (
        ("the new default value has an error", ["function get_size(x, size::Int = missing_function())\n    return size\nend\n"]),
        ("the default value gets an error later", ["function get_size(x, size::Int = 1)\n    return size\nend\n", "function get_size(x, size::Int = missing_function())\n    return size\nend\n"]),
        ("another method has an error", ["function get_size(x, size::Int = 1)\n    return size\nend\n\nfunction get_size(x::Vector, size::Int = 1)\n    return missing_function()\nend\n"]))
    with_case("ErrorAfterTypeParameter") do send, _
        code, _ = send("set", "main"; input = """
            function get_size(x::T, size::Int = 1) where {T}
                return size
            end

            function test_size()
                return get_size([1]) == 1
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        @test contains(tests, "\"passed\": 1")
        answer = ""
        for edit in edits
            _, answer = send("set", "main", "--all"; input = edit)
        end
        @test !contains(answer, "a fault in the server")
        @test contains(answer, "there is no function or struct missing_function")
    end
end

# KeptTypeAfterUpdate
#
# An instance keeps a type as a value, and an edit gives this type another description, for example with a new abstract type above it. After the update, the kept
# type is `===` to the type of the program (fault 84).

const KEPT_TYPE_PROGRAM = """
    abstract type Item end

    abstract type Shape <: Item end

    struct Small <: Item
        size::Int
    end

    struct Pair{T} <: Item
        value::T
    end

    function plus(a::Int, b::Int)
        return a + b
    end
    """

"The requests that must give `true` before and after each update."
const KEPT_TYPE_REQUESTS = ["small_type === Small", "typeof(small) === small_type", "small_type == Small", "pair_type === Pair{Int}", "plus_type === typeof(plus)", "item_type === Item",
                            "objectid(small_type) == objectid(Small)"]

@testset "a type that an instance keeps is the same type after an update" begin
    edits = ["the struct is below another abstract type" => "struct Small <: Shape\n    size::Int\nend\n",
             "the struct with a type parameter is below another abstract type" => "struct Pair{T} <: Shape\n    value::T\nend\n",
             "the abstract type is below a new one" => "abstract type Top end\n\nabstract type Item <: Top end\n",
             "the struct gets its first call" => "function (small::Small)(factor::Int)\n    return small.size * factor\nend\n",
             "the function gets another method" => "function plus(a::Int, b::Int, c::Int)\n    return a + b + c\nend\n",
             "another function is new" => "function minus(a::Int, b::Int)\n    return a - b\nend\n"]
    with_case("KeptTypeAfterUpdate") do send, _
        code, _ = send("set", "main"; input = KEPT_TYPE_PROGRAM)
        @test code == 0
        for (number, (name, edit)) in enumerate(edits)
            @testset "$name" begin
                branch = "edit-$number"
                send("branch", branch, "main")
                code, _ = send("start", branch, branch)
                @test code == 0
                for request in ("small = Small(1)", "small_type = Small", "pair_type = Pair{Int}", "plus_type = typeof(plus)", "item_type = Item")
                    code, _ = send("evaluate", branch, request)
                    @test code == 0
                end
                find_wrong_answers() = filter(request -> !contains(last(send("evaluate", branch, request)), "\"value\": \"true\""), KEPT_TYPE_REQUESTS)
                @test find_wrong_answers() == []
                code, answer = send("set", branch; input = edit)
                @test (code, contains(answer, "\"errors\": []")) == (0, true)
                code, _ = send("update", branch)
                @test code == 0
                @test find_wrong_answers() == []
                send("stop", branch)
            end
        end
    end
end

# PrintOfUnionAfterEdit
#
# A function prints a list of the type `Vector{Union{Nothing,X}}`, and in `X` stands a tuple, also as the type of a field. Then an edit takes a type of the tuple
# away. The edit is kept and has the error "there is no type MissingType", as in a new branch with the same text.

@testset "a function prints a list of $element, and $name" for element in ("Tuple{Item,Int}", "Union{Nothing,Tuple{Item,Int}}", "Holder", "Union{Nothing,Holder}"),
        (name, command, edit, message) in (
            ("Item goes away", ["delete", "main", "Item", "--all"], "", "was deleted"),
            ("Item gets a tuple with an unknown type", ["set", "main", "--all"], "struct Item\n    size::Tuple{MissingType,Int}\nend\n", "no type MissingType"))
    with_case("PrintOfUnionAfterEdit") do send, _
        code, _ = send("set", "main"; input = """
            struct Item
                size::Int
            end

            struct Holder
                part::Tuple{Item,Int}
            end

            function get_text(items::Vector{$element})
                return string(items)
            end

            function test_text()
                return get_text(Vector{$element}(undef, 0)) != ""
            end
            """)
        @test code == 0
        _, tests = send("test", "main", "--all")
        @test contains(tests, "\"passed\": 1")
        _, answer = send(command...; input = edit)
        @test !contains(answer, "a fault in the server")
        @test contains(answer, message)
        @test contains(answer, r"\"program\": \d")
    end
end

# ResultKeptAfterNewMethod
#
# A function with two methods is a value, as in `apply(area, square)`, and an edit adds a third method that wins for the value. The tests that call the function as a
# value run again, so `test` and `test --again` give the same result.

@testset "a new method runs the tests again that call the function as a value" begin
    program = """
        abstract type Shape end

        struct Square <: Shape
            size::Int
        end

        struct Circle <: Shape
            size::Int
        end

        function area(shape::Shape)
            return 1
        end

        function area(circle::Circle)
            return 1
        end

        function apply(action, value)
            return action(value)
        end

        function get_open(value)::Any
            return value
        end

        function test_value()
            return apply(area, Square(1)) == 1
        end

        function test_direct()
            return area(get_open(Square(1))) == 1
        end
        """
    new_method = """
        function area(square::Square)
            return 2
        end
        """
    with_case("ResultKeptAfterNewMethod") do send, _
        send("set", "main"; input = program)
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 2")
        send("set", "main"; input = new_method)
        # Both calls select the new method now, so both tests fail.
        _, answer = send("test", "main", "--all")
        @test contains(answer, "\"passed\": 0")
        _, answer = send("test", "main", "--again", "--all")
        @test contains(answer, "\"changed\": []")
    end
end

# TypeParameterOfPrintedStruct
#
# A struct gets a type parameter while a function prints a value of it. The edit is kept, and the branch has the answers of a new branch with the same text (fault
# 120).

@testset "a struct that a function prints gets a type parameter" begin
    new_struct = "struct Box{T}\n    value::T\nend\n"
    with_case("TypeParameterOfPrintedStruct") do send, _
        place = 0
        for type in ("Box", "Union{Box,Int}", "Union{Box,Nothing}", "Vector{Box}"), use in ("string(box)", "repr(box)", "hash(box)")
            @testset "$use with $type" begin
                branch = "edit-$(place += 1)"
                send("branch", branch, "main")
                code, _ = send("set", branch; input = "struct Box\n    value::Int\nend\n\nfunction use(box::$type)\n    return $use\nend\n")
                @test code == 0
                code, answer = send("set", branch, "--all"; input = new_struct)
                @test (code, contains(answer, "a fault in the server")) == (0, false)
                # The branch then has the answers of a new branch with the same text.
                _, text = send("show", branch, "Box")
                @test contains(text, "Box{T}")
            end
        end
    end
end

# LostTextInMerge
#
# A branch gives the field `tall` of `Label` a new name. Then a merge, or an edit of the program from before, brings a definition that has the old name as a value:
#
#     function get_by_value(item::Item)
#         name = :tall
#         return getfield(item, name)
#     end
#
# The answer has this definition under `texts`, in both directions of the merge, and also when the merge brings no open use such as `item.tall`.

@testset "a merge that brings the old name of a field as a value lists this text" begin
    structs = """
        abstract type Item end
        struct Label <: Item
            size::Int
            tall::Int
        end
        struct Icon <: Item
            tall::Int
        end
        function make_label()::Item
            return Label(1, 2)
        end
        """
    by_value = """
        function get_by_value(item::Item)
            name = :tall
            return getfield(item, name)
        end
        function test_by_value()
            return get_by_value(make_label()) == 2
        end
        """
    open_use = """
        function get_open(item::Item)
            return item.tall
        end
        """
    text_entry = "\"texts\": [{\"field\": \"Label.tall\", \"definitions\": [{\"slot\": \"get_by_value(Item)\""
    with_case("LostTextInMerge") do send, _
        _, answer = send("set", "main"; input = structs)
        first_program = match(r"\"program\": (\d+)", answer)[1]
        for (branch, uses) in ("with-open" => by_value * open_use, "text-only" => by_value)
            for name in ("$branch-use", "$branch-name", "$branch-edit", "$branch-other")
                send("branch", name, "main")
            end
            send("set", "$branch-use"; input = uses)
            for name in ("$branch-name", "$branch-edit", "$branch-other")
                send("rename", name, "Label.tall", "height")
            end
            @testset "$branch, the merge brings the new name" begin
                send("branch", "$branch-copy", "$branch-use")
                @test contains(send("merge", "$branch-other", "$branch-copy")[2], text_entry)
            end
            @testset "$branch, the merge brings the text" begin
                answer = send("merge", "$branch-use", "$branch-name")[2]
                @test contains(answer, "a value of Label has no field tall")
                @test contains(answer, text_entry)
            end
            @testset "$branch, an edit of the program from before brings the text" begin
                answer = send("set", "$branch-edit", "--from", first_program; input = uses)[2]
                @test contains(answer, "a value of Label has no field tall")
                @test contains(answer, text_entry)
            end
        end
    end
end

# CountOfBlockedFunctions
#
# After an edit, `blocked_count` counts only the functions that the program still needs (fault 174). In the program, `f0(Int)` and `apply(f0, Int)` call each other, and an edit of `f2` removes the last call
# of this pair from outside. The count and the errors are then those of a new branch with the same text.

@testset "an edit counts only the blocked functions that the program still has" begin
    others = """
        function apply(action, x)
        end
        function f4(d)::Int
            v = string((f5(d - 1), 1)[1])
            return d
        end
        """
    write_pair(last_line) = "function f0(d::T)::T where {T}\n    if d > 2\n        v = apply(f0, d - 1)\n    end\n    $last_line\nend\n"
    pair, wrong_pair = write_pair("return f4(d - 1) + 1"), write_pair("return f6(d - 1) + 1")
    caller = "function f2(d::Int)\n    apply(y -> f0(y), d - 1)\nend\n"
    # This function has an error of its own, because `apply` gives no value. So it needs no code of `f0`.
    wrong_caller = "function f2(d::Int)\n    v = string(apply(y -> f0(y), d - 1))\nend\n"
    no_caller = "function f2(d::Int)::Int\n    return 2\nend\n"
    steps = [(pair, caller, 2), (pair, wrong_caller, 0), (pair, caller, 2), (wrong_pair, wrong_caller, nothing), (wrong_pair, caller, nothing), (pair, caller, 2), (pair, no_caller, 0)]
    read_faults(answer) = (errors = match(r"\"errors\": (\[.*?\]), \"blocked_count\"", answer)[1], count = parse(Int, match(r"\"blocked_count\": (\d+)", answer)[1]))
    with_case("CountOfBlockedFunctions") do send, _
        foreach(index -> send("branch", "other-$index", "main"), eachindex(steps))
        for (index, (f0, f2, count)) in enumerate(steps)
            faults = read_faults(send("set", "main", "--all"; input = (index == 1 ? others : "") * f0 * f2)[2])
            @test faults == read_faults(send("set", "other-$index", "--all"; input = others * f0 * f2)[2])
            @test count === nothing || faults.count == count
        end
    end
end

# NameOfBlockedTest
#
# The field `error_in` of a blocked test names a definition with an error, because an agent reads and edits only definitions (fault 57). It names no method that waits itself, and no slot that the
# compiler makes, such as the one for the default values of a method.

@testset "a blocked test names the definition with the error" begin
    item = "struct Item\n    size::Int\nend\n"
    use = "function test_first()\n    find_first(1)\n    return true\nend\n"
    # `find_first` calls itself before it calls the method with the error.
    calls_itself = """
        function find_first(x::T, y = find_second(x))::Int where {T}
            before = find_first(Item(1))
            return 1
        end
        function find_second(x::T, y = 1)::Any where {T}
            return missing_function(x)
        end
        """
    # A call without the second value goes through a slot of the compiler.
    has_default = """
        function find_first(x::T, y::Int = 1) where {T}
            before = find_first(Item(1))
            return 1
        end
        """
    for (text, name) in ((calls_itself, "find_second(Any, Any)"), (has_default, "find_first(Any, Int)"))
        with_case("NameOfBlockedTest") do send, _
            answer = last(send("set", "main", "--all"; input = item * text * use))
            @test [error[1] for error in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\"", answer)] == [name]
            @test [error[1] for error in eachmatch(r"\"error_in\": \"([^\"]*)\"", answer)] == [name]
        end
    end
end

# UsesOfHandedName
#
# A struct hands each name that it does not have on to another struct. `giulia uses` lists `barrier.size` under `open_uses` of `Label.size` for both forms of the own
# method, `getproperty(barrier::Wrap, name::Symbol)` and `getproperty(barrier::T, name::Symbol) where {T<:Wrap}` (fault 128).

@testset "uses of a field whose name another struct hands on" begin
    start = """
        struct Label
            size::Int
        end

        abstract type Wrap end

        struct Barrier <: Wrap
            inner::Label
        end

        function get_size(barrier::Barrier)
            return barrier.size
        end

        function get_exact_size(barrier::T)::Any where {T}
            return barrier.size
        end

        function test_size()
            return get_size(Barrier(Label(5))) == 5 && get_exact_size(Barrier(Label(5))) == 5
        end

        """
    body = "\n    if hasfield(typeof(barrier), name)\n        return getfield(barrier, name)\n    end\n    return getproperty(getfield(barrier, :inner), name)\nend\n"
    heads = ["an abstract type" => "function Base.getproperty(barrier::Wrap, name::Symbol)::Any",
             "a type parameter" => "function Base.getproperty(barrier::T, name::Symbol)::Any where {T<:Wrap}"]
    with_case("UsesOfHandedName") do send, _
        for (place, (name, head)) in enumerate(heads)
            @testset "$name" begin
                branch = "edit-$place"
                send("branch", branch, "main")
                code, _ = send("set", branch, "--all"; input = start * head * body)
                @test code == 0
                _, answer = send("test", branch, "--all")
                @test contains(answer, "\"passed\": 1")
                _, answer = send("uses", branch, "Label.size")
                @test contains(answer, "get_size(Barrier)")
                @test contains(answer, "get_exact_size(Any)")
            end
        end
    end
end

close_case_server()
