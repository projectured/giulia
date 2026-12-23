# The methods with type parameters in both servers: what an answer says about them, the warnings about a call that stops the run, and the errors.

load_helpers("Example", "NamedProgram", "NewServerUse", "ServerUse")

const LARGEST_PROGRAM = """
    struct Label
        size::Int
    end

    struct Box{T}
        value::T
    end

    function get_largest(items::Vector{T}) where {T}
        requires(length(items) > 0)
        largest = items[1]
        for item in items
            if largest < item
                largest = item
            end
        end
        return largest
    end

    # The larger one of two values.
    function pick(first::T, second::T) where {T}
        items = [first, second]
        return get_largest(items)
    end

    function repeat_pick(value::T, count::Int = 2; scale::Int = 1) where {T}
        for place in 1:count * scale
            pick(value, value)
        end
        return count
    end

    function wrap(value::T) where {T}
        return Box{T}(value)
    end

    function find_label()
        labels = [Label(1), Label(2)]
        return get_largest(labels).size
    end

    function find_number()
        return get_largest([1, 2]) + pick(3, 4)
    end

    function use_default()
        count = 1
        return repeat_pick(Label(3)) + count
    end

    function use_keyword()
        return repeat_pick(3; scale = 2)
    end

    function use_closure()
        compute = (value::Label) -> pick(value, value)
        compute(Label(1))
        return 1
    end

    function test_label()
        return find_label() == 2
    end

    function test_number()
        return find_number() == 6 && use_keyword() == 2
    end

    function test_default()
        return use_default() == 3
    end

    function test_empty()
        return get_largest(Int[]) == 1
    end

    function test_box()
        return wrap(3).value == 3
    end
    """

const NO_ORDER = "there is no method isless(Label, Label) for the order of two values; write `Base.isless`"

@testset "the methods with type parameters in both servers" begin
    get_part(answer, name) = (found = match(Regex("\"$name\": (\\[.*?\\]|\\d+)(?=, \"[a-z_]+\": |\\})"), answer); found === nothing ? "" : String(found[1]))
    get_warnings(answer) = [(found[1], parse(Int, found[2]), found[3]) for found in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"line\": (\d+), \"message\": \"((?:[^\"\\]|\\.)*)\"\}", answer)]
    with_both_servers() do ask
        # A warning stands at the call of a definition that leads to the stop, and it says each step of the way.
        answer = ask("set"; input = LARGEST_PROGRAM)
        stop = "get_largest(Vector{T}) with T = Label, line 5: $NO_ORDER, so the run stops there"
        pick = "pick(T, T) with T = Label, line 4: $stop"
        @test get_part(answer, "errors") == "[]" && get_part(answer, "blocked_count") == "0"
        @test get_warnings(answer) == [("find_label()", 3, stop), ("use_closure()", 2, pick), ("use_default()", 3, "repeat_pick(T, Int) with T = Label, line 3: $pick")]
        # A caller is a definition whose text calls the method, for each type.
        get_callers(thing) = get_part(ask("show", thing), "callers")
        @test get_callers("get_largest") == "[\"find_label()\", \"find_number()\", \"pick(#1, #1)\", \"test_empty()\"]"
        @test get_callers("pick") == "[\"find_number()\", \"repeat_pick(Any, Int)\", \"use_closure()\"]"
        @test get_callers("repeat_pick") == "[\"use_default()\", \"use_keyword()\"]"
        @test contains(ask("uses", "wrap"), "\"slot\": \"test_box()\", \"lines\": [\"return wrap(3).value == 3\"]")
        # The run stops in the exact code, and the answer names the calls as the text of the program has them.
        answer = ask("explain", "test_default()")
        @test contains(answer, "\"exception\": \"MethodError\", \"reason\": \"$NO_ORDER\"") && contains(answer, "\"call\": \"get_largest([Label(3), Label(3)])\", \"expression\": \"largest < item\"")
        @test contains(answer, "{\"call\": \"use_default()\", \"expression\": \"repeat_pick(Label(3))\"}")
        @test contains(ask("explain", "test_empty()"), "the caller broke `length(items) > 0` of `get_largest(Vector)`") && contains(ask("explain", "test_number()"), "passed")
        # A method for the type takes the warnings away, and they come back without it.
        answer = ask("set"; input = "function Base.isless(a::Label, b::Label)\n    return a.size < b.size\nend")
        @test get_warnings(answer) == [] && contains(answer, "\"passed\": 4")
        @test length(get_warnings(ask("delete", "isless(Label, Label)"))) == 3
        # Another method can win for one type.
        answer = ask("set"; input = "function get_largest(items::Vector{Label})\n    return items[1]\nend")
        @test get_warnings(answer) == [] && get_callers("get_largest(Vector{Label})") == "[\"find_label()\", \"pick(#1, #1)\"]"
        # An error of the method itself blocks each definition that needs its result.
        answer = ask("set"; input = "function wrap(value::T) where {T}\n    return Box{T}(valeu)\nend")
        @test get_warnings(answer) == [("wrap(Any)", 2, "there is no variable or constant valeu")] && get_part(answer, "blocked_count") == "1"
        @test contains(answer, "{\"test\": \"test_box()\", \"error_in\": \"wrap(Any)\"}")
        @test contains(ask("show", "test_box"), "\"blocked_by\": \"wrap(Any)")
        # An error that one type alone brings names this type, and it goes away with the last call for the type.
        reading = """
            function change(items::Vector{Int})
                push!(items, 1)
                return 1
            end
            function change(items::Vector{String})
                return 2
            end
            function read_items(items::Vector{T})::Int where {T}
                declares(reads_only)
                return change(items)
            end
            function test_texts()
                return read_items(["a"]) == 2
            end
            """
        @test !contains(ask("set"; input = reading), "\"with T = ")
        answer = ask("set"; input = "function test_numbers()\n    return read_items([1]) == 1\nend")
        @test [(slot, line, first(split(message, ": "))) for (slot, line, message) in get_warnings(answer) if startswith(message, "with ")] == [("read_items(Vector)", 3, "with T = Int")]
        @test contains(answer, "{\"test\": \"test_numbers()\", \"error_in\": \"read_items(Vector) where {Int}\"}") && contains(ask("explain", "test_texts()"), "passed")
        ask("show", "read_items"), ask("show", "test_numbers"), ask("explain", "test_numbers()")
        @test !contains(ask("delete", "test_numbers"), "\"with T = ")
        ask("rename", "get_largest", "find_largest"), ask("rename", "Box", "Case"), ask("rename", "Label", "Tag")
        ask("delete", "wrap"), ask("test"), ask("show"), ask("list"), ask("move", "pick", "other.gl")
    end
end

@testset "a name for a type and a limit of a type parameter in both servers" begin
    with_both_servers() do ask
        ask("set"; input = """
            abstract type Item end
            struct Label <: Item
                size::Int
            end
            struct Box{T<:Item}
                value::T
            end
            const Cell = Box{Label}
            function is_same(a::T, b::T) where {T<:Item}
                return a === b
            end
            function read(box::Cell)
                return box.value.size
            end
            function test_cell()
                return read(Cell(Label(1))) == 1 && is_same(Label(1), Label(1))
            end
            """)
        @test contains(ask("show", "Cell"), "\"text\": \"const Cell = Box{Label}\"") && contains(ask("show", "is_same(#1<:Item, #1)"), "where {T<:Item}")
        @test contains(ask("uses", "Box"), "\"Cell\"") && all(contains(ask("uses", "Item"), "\"$slot\"") for slot in ("Label", "Box", "is_same(#1<:Item, #1)"))
        @test contains(ask("test"), "\"passed\": 1, \"problems\": []")
        ask("rename", "Box", "Case"), ask("rename", "Item", "Thing"), ask("rename", "Label", "Tag")
        @test contains(ask("show", "Cell"), "\"text\": \"const Cell = Case{Tag}\"") && contains(ask("test"), "\"passed\": 1, \"problems\": []")
        # A type outside of the limit has its error where the program names it.
        @test contains(ask("set"; input = "function make_wrong()\n    return Case{Int}(3)\nend"), "T of Case takes only a type below Thing, and not Int")
    end
end

@testset "the facts of a method with type parameters are those of each exact code that a call reaches" begin
    with_new_server(mktempdir()) do send
        send("set", "main"; input = LARGEST_PROGRAM * "\nfunction get_other(value::T) where {T}\n    return value\nend")
        get_facts(method) = last(send("explain", "main", method, "--facts"))
        @test [found[1] for found in eachmatch(r"\"method\": \"([^\"]*)\", \"facts\"", get_facts("get_largest"))] == ["get_largest(Vector) where {Int}", "get_largest(Vector) where {Label}"]
        @test contains(get_facts("find_number"), "{\"method\": \"find_number()\", \"line\": 2, \"step\": \"calls get_largest(Vector) where {Int}\"}")
        @test contains(get_facts("get_other"), "{\"method\": \"get_other(Any)\", \"step\": \"has type parameters, and no call gives them types\"}")
    end
end

@testset "a method with type parameters that calls itself in both servers" begin
    with_both_servers() do ask
        answer = ask("set"; input = """
            struct Box{T}
                value::T
            end
            function repeat_free(value::T, count::Int) where {T}
                if count == 0
                    return 1
                end
                return repeat_free(value, count - 1)
            end
            function test_repeat()
                return repeat_free(1, 9) == 1
            end
            function grow(value::T, count::Int)::Int where {T}
                if count == 0
                    return 1
                end
                return grow(Box(value), count - 1) + 1
            end
            function test_small()
                return grow(1, 4) == 6
            end
            function test_large()
                return grow(1, 9) == 10
            end
            """)
        # The method needs a written result type, as each other one, and only its exact code says so.
        message = "with T = Int: repeat_free(Any, Int) where {Int} calls itself and has no written result type"
        @test contains(answer, "\"errors\": [{\"slot\": \"repeat_free(Any, Int)\", \"line\": 5, \"message\": \"$message\"}]")
        @test contains(ask("show", "repeat_free"), "\"errors\": [{\"line\": 5, \"message\": \"$message\"}]")
        @test contains(ask("show", "test_repeat"), "\"blocked_by\": \"repeat_free(Any, Int) where {Int}\"")
        @test contains(ask("explain", "test_repeat()"), "test_repeat() can not run, because repeat_free(Any, Int) where {Int} has an error")
        # A traced run shows a value with types inside each other.
        small, large = ask("explain", "test_small()"), ask("explain", "test_large()")
        @test contains(small, "\"outcome\": \"failed\"") && contains(large, "\"outcome\": \"stopped\", \"reason\": \"a call of grow(T, Int) with T = Box{Box{Box{Box{Box{Int}}}}}, which has more than 5 types")
        @test contains(large, "\"call\": \"grow(Box{Box{Int}}(Box{Int}(1)), 7)\", \"expression\": \"grow(Box(value), count - 1)\"")
        ask("set"; input = "function take(box::Box{Box{Int}})\n    return box.value.value\nend\nfunction test_take()\n    return take(Box(Box(1))) == 2\nend")
        @test contains(ask("explain", "test_take()"), "{\"call\": \"take(Box{Box{Int}}(Box{Int}(1)))\", \"result\": \"1\"}")
    end
end
