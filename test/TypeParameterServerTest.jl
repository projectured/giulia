# The methods with type parameters in both servers: what an answer says about them, the warnings about a call that stops the run, and the errors.

load_helpers("Example", "HistoryComparison", "NamedProgram", "NewServerUse", "ServerUse")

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
        @test contains(ask("explain", "test_empty()"), "the caller broke `length(items) > 0` of `get_largest(Vector{T}) with T = Int`") && contains(ask("explain", "test_number()"), "passed")
        # A method for the type takes the warnings away, and they come back without it.
        answer = ask("set"; input = "function Base.isless(a::Label, b::Label)\n    return a.size < b.size\nend")
        @test get_warnings(answer) == [] && contains(answer, "\"passed\": 4")
        @test length(get_warnings(ask("delete", "isless(Label, Label)"))) == 3
        # Another method can win for one type.
        answer = ask("set"; input = "function get_largest(items::Vector{Label})\n    return items[1]\nend")
        @test get_warnings(answer) == [] && get_callers("get_largest(Vector{Label})") == "[\"find_label()\", \"pick(#1, #1)\"]"
        find_users(thing) = [found[1] for found in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"lines\"", ask("uses", thing))]
        @test find_users("get_largest(Vector{Label})") == ["pick(#1, #1)", "find_label()"] && find_users("get_largest(Vector)") == ["pick(#1, #1)", "find_number()", "test_empty()"]
        # An error of the method itself blocks each definition that needs its result.
        answer = ask("set"; input = "function wrap(value::T) where {T}\n    return Box{T}(valeu)\nend")
        @test get_warnings(answer) == [("wrap(Any)", 2, "there is no variable or constant valeu")] && get_part(answer, "blocked_count") == "1"
        @test contains(answer, "{\"test\": \"test_box()\", \"error_in\": \"wrap(Any)\"}")
        @test contains(ask("show", "test_box"), "\"blocked_by\": [\"wrap(Any)")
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
                declares(!writes)
                return change(items)
            end
            function test_texts()
                return read_items(["a"]) == 2
            end
            """
        @test !contains(ask("set"; input = reading), "\"with T = ")
        answer = ask("set"; input = "function test_numbers()\n    return read_items([1]) == 1\nend")
        @test [(slot, line, first(split(message, ": "))) for (slot, line, message) in get_warnings(answer) if startswith(message, "with ")] == [("read_items(Vector)", 3, "with T = Int")]
        @test contains(answer, "{\"test\": \"test_numbers()\", \"error_in\": \"read_items(Vector)\"}") && contains(ask("explain", "test_texts()"), "passed")
        ask("show", "read_items"), ask("show", "test_numbers"), ask("explain", "test_numbers()")
        @test !contains(ask("delete", "test_numbers"), "\"with T = ")
        ask("rename", "get_largest", "find_largest"), ask("rename", "Box", "Case"), ask("rename", "Label", "Tag")
        ask("delete", "wrap"), ask("test"), ask("show"), ask("list"), ask("move", "pick", "other.gl")
    end
end

# A struct with type parameters, its methods with braces, and their callers.
const QUEUE_PROGRAM = """
    struct Label
        size::Int
    end
    # A channel.
    mutable struct Queue{T}
        values::Vector{T}
        size::Int
    end
    # Makes an empty channel.
    function Queue{T}(size::Int) where {T}
        return Queue{T}(T[], size)
    end
    function Queue{T}(first::T, size::Int = 4; count::Int = 1) where {T}
        queue = Queue{T}(size)
        for place in 1:count
            push!(queue.values, first)
        end
        return queue
    end
    function Queue{Label}(size::String)
        return Queue{Label}(ncodeunits(size))
    end
    function take!(queue::Queue{T})::T where {T}
        requires(length(queue.values) > 0)
        return queue.values[1]
    end
    function use()
        queue = Queue{String}(3)
        return queue.size
    end
    function use_label()
        return take!(Queue{Label}(Label(3); count = 2)).size
    end
    function test_use()
        return use() == 3 && use_label() == 3
    end
    function test_empty()
        return take!(Queue{Label}("abc")).size == 1
    end
    function find_first(values::Vector{T}) where {T}
        if values[1] < values[2]
            return values[1]
        end
        return values[2]
    end
    function Queue{T}(values::Vector{T}, other::T) where {T}
        push!(values, other)
        return Queue{T}(find_first(values), 3)
    end
    function test_order()
        return Queue{Label}([Label(1)], Label(2)).size == 3
    end
    """

@testset "the methods of a type in braces in both servers" begin
    with_both_servers() do ask
        holds(answer, parts...) = all(part -> contains(answer, part), parts)
        answer = ask("set"; input = QUEUE_PROGRAM)
        # A test whose exact code always stops has a warning and no error.
        @test holds(answer, "\"errors\": []", "\"blocked_count\": 0", "{\"slot\": \"test_order()\", \"line\": 2, \"message\": \"Queue{T}(Vector{T}, T) with T = Label, line 3: find_first(Vector{T}) with T = Label, line 2: $NO_ORDER")
        @test holds(answer, "\"slot\": \"Queue{#1}(Int)\", \"change\": \"added\"", "\"slot\": \"Queue{#1}(#1, Int)\"", "\"slot\": \"Queue{#1}(Vector{#1}, #1)\"", "\"slot\": \"Queue{Label}(String)\"")
        # A command names the method by its slot, and the answer has its callers of each type.
        @test holds(ask("show", "Queue{#1}(Int)"), "\"text\": \"# Makes an empty channel.\\nfunction Queue{T}(size::Int) where {T}\\n", "\"callers\": [\"Queue{#1}(#1, Int)\", \"Queue{Label}(String)\", \"use()\"]")
        @test holds(ask("show", "Queue{Label}(String)"), "\"result\": \"Queue{Label}\"", "\"callers\": [\"test_empty()\"]")
        @test holds(ask("show", "Queue"), "\"text\": \"# A channel.\\nmutable struct Queue{T}")
        @test holds(ask("uses", "Queue"), "{\"slot\": \"Queue{#1}(Int)\", \"lines\": [\"return Queue{T}(T[], size)\"]}", "{\"slot\": \"Queue{Label}(String)\", \"lines\": [\"return Queue{Label}(ncodeunits(size))\"]}", "\"use()\"")
        @test holds(ask("uses", "Label"), "{\"slot\": \"Queue{Label}(String)\", \"lines\": [\"function Queue{Label}(size::String)\", \"return Queue{Label}(ncodeunits(size))\"]}")
        # The uses of one method are its calls, also those of an exact code. A method that no call reaches can call each method of the name.
        find_users(thing) = [found[1] for found in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"lines\"", ask("uses", thing))]
        @test find_users("Queue{#1}(Int)") == ["Queue{#1}(#1, Int)", "Queue{Label}(String)", "use()"]
        @test find_users("Queue{#1}(#1, Int)") == ["use_label()"] && find_users("Queue{Label}(String)") == ["test_empty()"] && find_users("Queue{#1}(Vector{#1}, #1)") == ["test_order()"]
        # The call in a condition is a use, also when the exact code gives no value after an error, so that it does not know the types of the condition.
        ask("set"; input = "function is_small(size::Int)\n    return size < 9\nend\nfunction is_small(name::String)\n    return true\nend\n" *
                           "function get_size(size::Int, item::T) where {T}\n    provides(result -> is_small(size))\n    return get_other(size)\nend\nfunction use_size()\n    return get_size(3, \"a\")\nend")
        @test find_users("is_small(Int)") == ["get_size(Int, Any)"] && find_users("is_small(String)") == []
        # The explanations have the names of the program.
        @test holds(ask("explain", "test_empty()"), "the caller broke `length(queue.values) > 0` of `take!(Queue{T}) with T = Label`", "\"expression\": \"take!(Queue{Label}(\\\"abc\\\"))\"")
        @test holds(ask("explain", "test_order()"), "\"exception\": \"MethodError\", \"reason\": \"$NO_ORDER\"", "\"call\": \"Queue{Label}([Label(1), Label(2)], Label(2))\"")
        @test holds(ask("explain", "test_use()"), "passed")
        # An edit with another name of the type parameter changes the same method.
        answer = ask("set"; input = "function Queue{S}(size::Int) where {S}\n    return Queue{S}(S[], size + 1)\nend")
        @test holds(answer, "\"changes\": [{\"slot\": \"Queue{#1}(Int)\", \"change\": \"changed\"")
        @test holds(ask("explain", "test_use()"), "\"first_difference\": {\"call\": \"Queue{String}(3)\", \"place\": \"result.size\", \"before\": \"3\", \"now\": \"4\"")
        # A new name of the struct is in each method, and a new name of a type in the slots that name it.
        ask("rename", "Queue", "Row"), ask("rename", "Label", "Tag")
        @test holds(ask("show", "Row{Tag}(String)"), "\"text\": \"function Row{Tag}(size::String)\\n    return Row{Tag}(ncodeunits(size))\\nend\"")
        @test holds(ask("show", "Row{#1}(Int)"), "\"text\": \"function Row{S}(size::Int) where {S}\\n    return Row{S}(S[], size + 1)\\nend\"")
        # The callers of a method that is gone name the methods that stay.
        @test holds(ask("delete", "Row{Tag}(String)"), "there is no Row{Tag}(String); Row{Tag} exists as Row{#1}(#1, Int), Row{#1}(Int), Row{#1}(Vector{#1}, #1), Row{Tag}(Vector{Tag}, Int)")
        @test holds(ask("set"; input = "function Row{T}(values, size) where {T}\n    return Row{T}(size)\nend"), "Row{#1}(Any, Any) takes the same values as the default constructor of Row")
        @test holds(ask("move", "Row{#1}(Int)", "other.gl"), "{\"slot\": \"Row{#1}(Int)\", \"change\": \"moved\", \"group\": \"other.gl\"}")
        # The methods go with the struct.
        answer = ask("delete", "Row")
        @test !holds(ask("list", "--all"), "Row{")
        ask("test")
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
        # Each exact code has its own depth of the calls.
        @test count("\"call_depth\": {\"value\": 1}", get_facts("get_largest")) == 2
        @test contains(get_facts("find_number"), "\"call_depth\": {\"value\": 3, ") &&
              contains(get_facts("get_other"), "\"call_depth\": {\"value\": \"unknown\", \"cause\": [{\"method\": \"get_other(Any)\", \"step\": \"has type parameters, ")
    end
end

@testset "the facts of a struct with type parameters name each condition and the exact codes that can break it" begin
    text = """
        struct Box{T}
            items::Vector{T}
            count::Int
        end
        maintains(Box, box -> box.count <= length(box.items))
        struct Pile{T}
            items::Vector{T}
        end
        maintains(Pile{Int}, pile -> length(pile.items) < 9)
        maintains(Pile{String}, pile -> length(pile.items) < 5)
        function add!(box::Box{T}, item::T) where {T}
            push!(box.items, item)
            return box
        end
        function grow!(pile::Pile{T}, item::T) where {T}
            push!(pile.items, item)
            return nothing
        end
        function use()
            add!(Box([1], 0), 2)
            add!(Box(["a"], 0), "b")
            grow!(Pile([1]), 2)
            grow!(Pile(["a"]), "b")
            grow!(Pile([1.5]), 2.5)
            return 1
        end
        """
    with_new_server(mktempdir()) do send
        send("set", "main"; input = text)
        ask(arguments...) = last(send(first(arguments), "main", Base.tail(arguments)...))
        step(method, type, name) = "{\"method\": \"$method where {$type}\", \"line\": 2, \"step\": \"`push!` changes an array of $name\"}"
        make(line, name) = "{\"method\": \"use()\", \"line\": $line, \"step\": \"makes a value of the type $name\"}"
        condition(slot, steps...) = "{\"condition\": \"$slot\", \"can_break\": [$(join(steps, ", "))]}"
        add, grow = "add!(Box{#1}, #1)", "grow!(Pile{#1}, #1)"
        @test contains(ask("explain", "Box", "--facts"), "\"conditions\": [" * condition("maintains(Box)", step(add, "Int", "Box"), step(add, "String", "Box"), make(2, "Box"), make(3, "Box")) * "]")
        numbers = condition("maintains(Pile{Int})", step(grow, "Int", "Pile{Int}"), make(4, "Pile{Int}"))
        texts = condition("maintains(Pile{String})", step(grow, "String", "Pile{String}"), make(5, "Pile{String}"))
        @test contains(ask("explain", "Pile", "--facts"), "\"conditions\": [$numbers, $texts]")
        @test contains(ask("show", "maintains(Pile{Int})"), "\"text\": \"maintains(Pile{Int}, pile -> length(pile.items) < 9)\"")
        @test contains(ask("uses", "maintains(Box)"), "{\"slot\": \"$add\", \"lines\": [\"push!(box.items, item)\"]}")
    end
end

# The compiler gives the condition of `Row` the type parameters of the struct, and their limits name `Row` again. The run selects the method in `use`, whose general code has an
# error, so the checker knows this code only as the one that blocks the call, also when the caller has an error of its own.
@testset "the uses of a struct whose limit names it, and of a method that the run selects" begin
    text = """
        struct Row{T<:Row}
            items::Vector{T}
        end
        maintains(Row, row -> length(row.items) < 9)
        function draw(value::Int)
            return 1
        end
        function draw(value::T) where {T}
            return missing_value
        end
        function use(value)
            return draw(value)
        end
        function use_wrong(value)
            size = missing_size
            return draw(value)
        end
        """
    with_new_server(mktempdir()) do send
        send("set", "main"; input = text)
        ask(arguments...) = last(send(first(arguments), "main", Base.tail(arguments)...))
        @test contains(ask("uses", "Row"), "{\"slot\": \"maintains(Row)\", \"lines\": [\"maintains(Row, row -> length(row.items) < 9)\"]}")
        @test contains(ask("show", "draw(Any)"), "\"callers\": [\"use(Any)\", \"use_wrong(Any)\"]")
        @test all(contains(ask("uses", "draw(Any)"), "{\"slot\": \"$slot\", \"lines\": [\"return draw(value)\"]}") for slot in ("use(Any)", "use_wrong(Any)"))
    end
end

# The type `Box{Float64}` stands in no text of the program. The run of a test and that of a profile make it.
@testset "a run that can not make a type says so, and changes nothing" begin
    text = """
        struct Box{T}
            value::T
        end
        mutable struct Counter
            count::Int
        end
        function wrap(value::T) where {T}
            return Box{T}(value)
        end
        function count_wraps(value, counter::Counter)
            counter.count = counter.count + 1
            wrap(value)
            return counter.count
        end
        function get_limit()
            return 1
        end
        function find_value()::Any
            return 2.5
        end
        function test_count()
            return count_wraps(find_value(), Counter(0)) == get_limit()
        end
        """
    with_new_server(mktempdir()) do send
        ask(arguments...; options...) = last(send(first(arguments), "main", Base.tail(arguments)...; options...))
        ask("set"; input = text)
        @test contains(ask("test", "--again"), "\"passed\": 1,")
        @test contains(ask("profile", "test_count", "--time", "1"), "\"function\": \"test_count()\"")
        ask("set"; input = "function get_limit()\n    return 2\nend")
        @test contains(ask("test", "--again"), "\"outcome\": \"failed\"")
        answer = ask("explain", "test_count")
        @test contains(answer, "\"note\": \"the run for the explanation stopped before the end of the test, because the test makes a type that no code of its run names\"")
        @test contains(answer, "\"reason\": \"a type that no code of this run names, in a run for an explanation, is not in the language yet\"")
        ask("start", "worker")
        evaluate(code) = last(send("evaluate", "worker", code))
        evaluate("counter = Counter(0)")
        @test contains(evaluate("count_wraps(find_value(), counter)"), "\"reason\": \"a type that no code of this run names, in a run whose program can change, is not in the language yet\"")
        @test contains(evaluate("counter.count"), "\"value\": \"0\"")
        # The text of this request names the type.
        @test contains(evaluate("wrap(2.5)"), "\"value\": \"Box{Float64}(2.5)\"")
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
        message = "with T = Int: repeat_free(Any, Int) calls itself and has no written result type"
        @test contains(answer, "\"errors\": [{\"slot\": \"repeat_free(Any, Int)\", \"line\": 5, \"message\": \"$message\"}]")
        @test contains(ask("show", "repeat_free"), "\"errors\": [{\"line\": 5, \"message\": \"$message\"}]")
        @test contains(ask("show", "test_repeat"), "\"blocked_by\": [\"repeat_free(Any, Int) where {Int}\"]")
        @test contains(ask("explain", "test_repeat()"), "test_repeat() can not run, because repeat_free(Any, Int) has an error")
        # A traced run shows a value with types inside each other.
        small, large = ask("explain", "test_small()"), ask("explain", "test_large()")
        @test contains(small, "\"outcome\": \"failed\"") && contains(large, "\"outcome\": \"stopped\", \"reason\": \"a call of grow(T, Int) with T = Box{Box{Box{Box{Box{Box{Box{Box{Int}}}}}}}}, which has more than 8 types")
        @test contains(large, "\"call\": \"grow(Box{Box{Int}}(Box{Int}(1)), 7)\", \"expression\": \"grow(Box(value), count - 1)\"")
        ask("set"; input = "function take(box::Box{Box{Int}})\n    return box.value.value\nend\nfunction test_take()\n    return take(Box(Box(1))) == 2\nend")
        @test contains(ask("explain", "test_take()"), "{\"call\": \"take(Box{Box{Int}}(Box{Int}(1)))\", \"result\": \"1\"}")
    end
end

# The caller has the only error, and its message names the method that needs the result type.
@testset "a method takes a closure of its caller and has no written result type in both servers" begin
    with_both_servers() do ask
        answer = ask("set"; input = """
            function apply(action::T) where {T}
                return action()
            end
            function test_apply()
                return apply(() -> 1) == 1
            end
            """)
        @test contains(answer, "{\"slot\": \"test_apply()\", \"line\": 2, \"message\": \"test_apply() gives a closure of its own to apply(Any), which needs a written result type\"}")
        @test !contains(answer, "calls itself")
        ask("set"; input = "function apply(action::T)::Int where {T}\n    return action()\nend")
        @test contains(ask("test"), "\"passed\": 1")
    end
end

# A method can call itself with a known type, as `again(nothing)`. Then its check needs the result type of its own exact code, and the exact code has the error.
@testset "a method in a circle with its exact code names the missing result type in both servers" begin
    with_both_servers() do ask
        answer = ask("set"; input = """
            function again(value::T) where {T}
                return again(nothing)
            end
            function test_again()
                return again(1) == 1
            end
            """)
        message = "with T = Nothing: again(Any) calls itself and has no written result type"
        @test contains(answer, "\"errors\": [{\"slot\": \"again(Any)\", \"line\": 2, \"message\": \"$message\"}]")
        @test contains(ask("show", "again"), "\"errors\": [{\"line\": 2, \"message\": \"$message\"}]")
        @test contains(ask("explain", "test_again()"), "can not run, because again(Any) has an error")
        # The same through a second method.
        answer = ask("set"; input = """
            function go(value::T) where {T}
                return back(nothing)
            end
            function back(value::T) where {T}
                return go(nothing)
            end
            """)
        for (name, other) in ("go" => "back", "back" => "go")
            message = "with T = Nothing: $name(Any) calls itself through $other(Any), and none of them has a written result type"
            @test (name, contains(answer, "{\"slot\": \"$name(Any)\", \"line\": 2, \"message\": \"$message\"}")) == (name, true)
        end
        # A path without the call gives the result type. An error of another function in the exact code is no circle.
        answer = ask("set"; input = """
            function again(value::T) where {T}
                if value isa Nothing
                    return 1
                end
                return again(nothing)
            end
            function make_broken()
                return find_nothing()
            end
            function go(value::T) where {T}
                if !(value isa Nothing)
                    return back(nothing)
                end
                return make_broken()
            end
            function back(value::T) where {T}
                return go(nothing)
            end
            function stay(value::T)::Int where {T}
                return stay(nothing)
            end
            function test_back()
                return back(1) == 1
            end
            """)
        @test count("\"message\":", answer) == 1 && contains(answer, "{\"slot\": \"make_broken()\", \"line\": 2")
        for name in ("go", "back")
            @test (name, contains(ask("show", name), "\"errors\": [], \"blocked_by\": [\"make_broken()\"]")) == (name, true)
        end
        @test contains(ask("explain", "test_back()"), "test_back() can not run, because make_broken() has an error")
        @test contains(ask("show", "stay"), "\"errors\": [], \"blocked_by\": []") && contains(ask("test"), "\"passed\": 1")
        # The exact code has the error, and it blocks a method that blocks its own method. So the method must not hide the error.
        for (argument, name, caller) in ((1, "step(value::Int)", "step(1)"), ("open_value(1)", "step(value::Any)", "walk(Box(1))"))
            answer = ask("set"; input = """
                struct Box{T}
                    value::T
                end
                function open_value(value)::Any
                    return value
                end
                function walk(value::T) where {T}
                    first = walk(value)
                    return step($argument)
                end
                function $name
                    return walk(Box(1))
                end
                function test_walk()
                    $caller
                    return true
                end
                """)
            message = "{\"slot\": \"walk(Any)\", \"line\": 2, \"message\": \"with T = Box{Int}: walk(Any) calls itself and has no written result type\"}"
            @test (caller, count("walk(Any) calls itself", answer), contains(answer, message)) == (caller, 1, true)
            @test (caller, contains(ask("explain", "test_walk()"), "test_walk() can not run, because walk(Any) has an error")) == (caller, true)
        end
        # The circle goes through a call that selects its method when the program runs. `climb(value)` calls itself with a larger type each time.
        answer = ask("set"; input = """
            function descend(value::Any)
                return climb(1)
            end
            function climb(value::T) where {T}
                if value isa Nothing
                    descend(open_value(value))
                end
                return climb(Box(value))
            end
            """)
        @test contains(answer, "{\"slot\": \"descend(Any)\", \"line\": 2, \"message\": \"descend(Any) calls itself through climb(Any), and none of them has a written result type\"}")
        @test contains(ask("show", "climb"), "\"blocked_by\": [\"descend(Any)\"]")
        # The edit takes the type parameter away, and the program before has a call of `climb` with 9 types inside each other.
        @test !contains(ask("set"; input = "function climb(value)\n    return 1\nend\n"), "\"error\":")
        @test contains(ask("show", "climb"), "\"errors\": [], \"blocked_by\": []")
    end
end

# An error in the line of a function blocks each method of the function, so the walk from a caller to the error goes through the method with type parameters.
@testset "a wrong set of a function blocks its methods with type parameters in both servers" begin
    with_both_servers() do ask
        answer = ask("set"; input = """
            const SIZE = 1
            keeps(measure, SIZE)
            function measure(value::T) where {T}
                return 1
            end
            function measure(value::Int, count::T; scale::Int = 1) where {T}
                return 2
            end
            function measure(value::Bool)
                return 3
            end
            function test_measure()
                return measure("a") == 1 && measure(1, "a") == 2
            end
            """)
        @test count("\"message\":", answer) == 1 && contains(answer, "SIZE is no set of restrictions")
        for method in ("measure(Any)", "measure(Int, Any)", "measure(Bool)")
            @test (method, contains(ask("show", method), "\"errors\": [], \"blocked_by\": [\"measure\"]")) == (method, true)
        end
        @test ask("explain", "test_measure()") == "{\"error\": \"test_measure() can not run, because measure has an error\"}\n"
        ask("set"; input = "keeps(measure, !writes)")
        @test contains(ask("test"), "\"passed\": 1, \"problems\": []")
    end
end

# The text knows the struct of `holder.size` for `holder::Holder{T}`, so the use has the number of the field. In a general code, the run finds the struct of the value.
@testset "a general code reads the fields of a struct with type parameters" begin
    with_both_servers() do ask
        answer = ask("set"; input = """
            mutable struct Holder{T}
                items::Vector{T}
                size::Int
                next::Union{Nothing,Holder{T}}
            end
            abstract type Thing end
            mutable struct Node <: Thing
                value::Int
            end
            function count_items(holder::Holder{T}, key::S)::Int where {T, S}
                return holder.size
            end
            function count_items(holder::Holder{T})::Int where {T}
                return length(holder.items)
            end
            function count_all(holder::Holder{T}, key::S)::Int where {T,S}
                next = holder.next
                if next === nothing
                    return holder.size
                end
                return holder.size + next.size + count_all(next, key)
            end
            function add_item(holder::Holder{T}, key::S)::Int where {T,S}
                holder.size = holder.size + 1
                holder.size = holder.size + 1
                return holder.size
            end
            function use_names(holder::Holder{T}, key::S)::Int where {T,S}
                setfield!(holder, :size, getfield(holder, :size) + 1)
                if isdefined(holder, :next)
                    return getfield(holder, :size)
                end
                return 0
            end
            function use_closure(holder::Holder{T}, key::S)::Int where {T,S}
                read_size = () -> holder.size
                add_size = (count::Int) -> holder.size + count
                return read_size() + add_size(1)
            end
            function hide(value)::Any
                return value
            end
            function make_holder()
                return Holder{Int}([1, 2], 2, Holder{Int}([3], 1, nothing))
            end
            function count_for(holder::Holder{Int}, thing::Thing)::Int
                return count_items(holder, thing)
            end
            function test_struct()
                return count_for(make_holder(), Node(1)) == 2
            end
            function test_length()
                return count_items(hide(make_holder())) == 2
            end
            function test_all()
                return count_all(hide(make_holder()), hide(1)) == 4
            end
            function test_write()
                holder = make_holder()
                return add_item(hide(holder), hide("a")) == 4 && holder.size == 4
            end
            function test_names()
                holder = make_holder()
                return use_names(hide(holder), hide("a")) == 3 && holder.size == 3
            end
            function test_closure()
                return use_closure(hide(make_holder()), hide(1)) == 5
            end
            """)
        @test contains(answer, "\"passed\": 6, \"problems\": []")
        # A new name of the field reaches each use, and the code stays. A new test finds the field by its name of now.
        @test contains(ask("rename", "Holder.size", "count"), "\"errors\": []")
        @test contains(ask("show", "add_item"), "holder.count")
        # The two fields of one type change their places, and no code changes. The call of the test reads the other one now.
        answer = ask("set"; input = """
            struct Span{T}
                first::Int
                last::Int
                value::T
            end
            function get_first(span::Span{T}, key::S)::Int where {T,S}
                return span.first
            end
            function test_again()
                return count_for(make_holder(), Node(2)) == 2 && add_item(hide(make_holder()), hide(2)) == 4
            end
            function test_span()
                return get_first(hide(Span{Int}(1, 2, 3)), hide("a")) == 1
            end
            """)
        @test contains(answer, "\"passed\": 8, \"problems\": []")
        answer = ask("set"; input = "struct Span{T}\n    last::Int\n    first::Int\n    value::T\nend")
        @test contains(answer, "{\"test\": \"test_span()\", \"outcome\": \"failed\"")
    end
end

@testset "a general code in both servers" begin
    with_both_servers() do ask
        answer = ask("set"; input = """
            function describe(values::Vector{T}) where {T}
                return "array"
            end
            function describe(value)
                return "other"
            end
            function fill(value::T, count::Int) where {T}
                if count > 4
                    return length(T(value))
                elseif count > 3
                    return length(string(round(T, 1.5)))
                elseif count > 2
                    items = T[]
                    push!(items, value)
                end
                return count
            end
            function count_boxes(value)
                return 0
            end
            function count_boxes(boxes::Vector{T}) where {T}
                return count_boxes(boxes[1]) + 1
            end
            function use(value)
                return describe(value)
            end
            function use_fill(value, count::Int)
                return fill(value, count)
            end
            function test_array()
                return use([1]) == "array"
            end
            function test_other()
                return use(1) == "other"
            end
            function test_small()
                return use_fill("a", 1) == 1
            end
            function test_large()
                return use_fill("a", 3) == 3
            end
            function test_parts()
                return use_fill("a", 4) == 4
            end
            function test_made()
                return use_fill("abc", 5) == 3
            end
            """)
        stop = "\"reason\": \"the type T in a call that selects its method in the run"
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 5, \"problems\": [{\"test\": \"test_parts()\", \"outcome\": \"stopped\", $stop")
        # The slot of the code is in no text for the person, and the place of the stop is that of the definition.
        answer = ask("explain", "test_parts()")
        @test contains(answer, "\"call\": \"fill(\\\"a\\\", 4)\", \"expression\": \"T\", \"callers\": [{\"call\": \"use_fill(\\\"a\\\", 4)\", \"expression\": \"fill(value, count)\"}")
        # A run selects among the methods that the program has now.
        answer = ask("set"; input = "function describe(values::Vector{Int})\n    return \"numbers\"\nend")
        @test contains(answer, "{\"test\": \"test_array()\", \"outcome\": \"failed\"")
        answer = ask("delete", "describe(Vector{Int})")
        @test contains(answer, "\"passed\": 5")
        answer = ask("set"; input = "function describe(values::Vector{T}) where {T}\n    return \"list\"\nend")
        @test contains(answer, "{\"test\": \"test_array()\", \"outcome\": \"failed\"")
        answer = ask("delete", "describe(Vector)")
        @test contains(answer, "{\"test\": \"test_array()\", \"outcome\": \"failed\"") && contains(answer, "\"used\": [\"describe(Any)\"")
        # With a value of an open type, the method can call itself, and no call with an exact type does.
        answer = ask("set"; input = "function use_boxes(value)\n    return count_boxes(value)\nend")
        @test contains(answer, "for a call that selects in the run: count_boxes(Vector) calls itself and has no written result type")
        answer = ask("set"; input = "function count_boxes(boxes::Vector{T})::Int where {T}\n    return count_boxes(boxes[1]) + 1\nend\nfunction test_boxes()\n    return use_boxes([[1]]) == 2\nend")
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 5, ")
    end
end

@testset "a circle through the general code of a method that stops is an error of the method" begin
    # The general code of `draw(Kept)` stops at the `T` of `round(T, 1.5)`, so the check of this code does not see the call that closes the circle. The field `items` makes `T` a type:
    # without it, `T` can be a number too, and then it is a value with a text.
    make_program(result) = """
        struct Plain
            value::Any
        end
        struct Kept{T}
            value::Any
            items::Vector{T}
        end
        function draw(plain::Plain)::Nothing
            draw(plain.value)
            return nothing
        end
        function draw(kept::Kept{T})$result where {T}
            print(round(T, 1.5))
            draw(kept.value)
            return nothing
        end
        function draw(value::Int)::Nothing
            print(value)
            return nothing
        end
        function test_plain()
            draw(Plain(Plain(1)))
            return true
        end
        """
    with_both_servers() do ask
        answer = ask("set", "--all"; input = make_program(""))
        @test contains(answer, "\"errors\": [{\"slot\": \"draw(Kept)\", \"line\": 3, \"message\": \"draw(Kept) calls itself and has no written result type\"}]")
        @test contains(ask("show", "draw(Plain)"), "\"blocked_by\": [\"draw(Kept)\"]")
        answer = ask("set"; input = "function draw(kept::Kept{T})::Nothing where {T}\n    print(round(T, 1.5))\n    draw(kept.value)\n    return nothing\nend")
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 1")
    end
    # Two methods that wait for each other name each other.
    with_both_servers() do ask
        answer = ask("set", "--all"; input = """
            struct Left{T}
                value::Any
                items::Vector{T}
            end
            struct Right{T}
                value::Any
                items::Vector{T}
            end
            function draw(left::Left{T}) where {T}
                print(round(T, 1.5))
                paint(left.value)
                return nothing
            end
            function paint(right::Right{T}) where {T}
                print(round(T, 1.5))
                draw(right.value)
                return nothing
            end
            """)
        for (method, other) in (("draw(Left)", "paint(Right)"), ("paint(Right)", "draw(Left)"))
            @test contains(answer, "\"message\": \"$method calls itself through $other, and none of them has a written result type\"")
        end
    end
end

@testset "a definition with an error before its call is a caller too" begin
    calls = """
        function make_broken()
            return find_nothing()
        end
        function count_items(items::Vector{T}, first::Int = 1) where {T}
            return length(items) - first
        end
        function add_size(size::Int, other::Int = 2)
            return size + other
        end
        function use_calls()
            start = find_start(1)
            broken = make_broken()
            return find_nothing(broken, count_items([1]), add_size(3))
        end
        """
    with_both_servers() do ask
        ask("set"; input = calls)
        for method in ("count_items(Vector,Int)", "add_size(Int,Int)")
            @test contains(ask("show", method), "\"callers\": [\"use_calls()\"]")
        end
    end
end

# With other settings of the compiler, the server checks a program again, and it takes the answers that still hold from the store. Only the caller with an error asks
# for the exact code here, so no code brings the answer about it.
@testset "a new check has the warnings of an exact code that only a function with an error calls" begin
    program = """
        function read_size(box::T) where {T}
            return box.size
        end
        function use_size()
            return find_nothing(read_size(1))
        end
        """
    mktempdir() do folder
        warning = "\"warnings\": [{\"slot\": \"use_size()\", \"line\": 2, \"message\": \"read_size(T) with T = Int, line 2: Int has no field size, so the run stops there\"}]"
        with_new_server(send -> (@test contains(last(send("set", "main"; input = program)), warning)), folder; seed = 1)
        with_new_server(folder; seed = 1, settings = "copy limit=0") do send
            for number in 1:2
                @test contains(last(send("set", "main"; input = "const NUMBER = $number")), warning)
            end
        end
    end
end

# The small code that computes a default value has no text, so an error or a warning about it stands at the first line of the method.
@testset "an error in the code of a default value stands in the method with type parameters, in both servers" begin
    label = "struct Box\n    size::Int\nend\nfunction label(shape::Box)\n    return measure(shape)\nend\n"
    with_both_servers() do ask
        answer = ask("set"; input = label * "function measure(shape::T, scale::Int = 1) where {T}\n    return measure(shape)\nend")
        message = "\"line\": 1, \"message\": \"with T = Box: measure(Any) calls itself through measure(Any, Int), and none of them has a written result type\"}]"
        @test contains(answer, "\"errors\": [{\"slot\": \"measure(Any, Int)\", $message, \"blocked_count\": 1, ")
        @test contains(ask("show", "measure"), "\"errors\": [{$message")
        @test contains(ask("set"; input = "function other()\n    return 1\nend"), "\"blocked_count\": 1, ")
    end
    # A default value that does not fit for one type stops each run with this type. This is a warning at the call.
    with_both_servers() do ask
        answer = ask("set"; input = label * "function measure(shape::T, scale::Int = shape) where {T}\n    return scale\nend")
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0, ")
        @test contains(answer, "{\"slot\": \"label(Box)\", \"line\": 2, \"message\": \"measure(T) with T = Box, line 1: there is no measure(Box, Box); measure exists as measure(Any, Int), so the run stops there\"}]")
        @test contains(ask("set"; input = "function other()\n    return 1\nend"), "\"slot\": \"label(Box)\", \"line\": 2")
    end
    # A method that calls itself asks for its own result type while the check of the default value has no answer yet.
    with_both_servers() do ask
        answer = ask("set"; input = "function measure(shape::T, scale = count_all(shape)) where {T}\n    return 1 + measure(1.5)\nend\nfunction count_all(value::Int)\n    return value\nend\n" *
                                    "function test_default()\n    return measure(2) == 2\nend")
        @test contains(answer, "\"outcome\": \"stopped\", \"exception\": \"MethodError\", \"reason\": \"there is no count_all(Float64); count_all exists as count_all(Int)\"")
    end
    # The same for the default value of a keyword. The test runs until the stop, so no function is blocked.
    for (parameters, call) in (("; scale::Int = shape", "measure(shape)"), ("; name::Int = 1, scale::Int = shape", "measure(shape; name = 2)")), result in ("", "::Int")
        with_both_servers() do ask
            answer = ask("set"; input = replace(label, "measure(shape)" => call) * "function measure(shape::T$parameters)$result where {T}\n    return scale\nend\n" *
                                              "function test_label()\n    label(Box(1))\n    return true\nend\nfunction test_scale()\n    return measure(Box(1); scale = 2) == 2\nend")
            @test contains(answer, "\"errors\": [], \"blocked_count\": 0, ") && contains(answer, "\"passed\": 1, ")
            warning = "with T = Box, line 1: the keyword scale needs Int, shape gives Box, so the run stops there\"}"
            @test contains(answer, "{\"slot\": \"label(Box)\", \"line\": 2, \"message\": \"measure(T) $warning")
            @test contains(ask("test"), "\"outcome\": \"stopped\", \"exception\": \"MethodError\", \"reason\": \"no method fits the call measure(Any, Any")
        end
    end
end

# The compiler has no layout for `Vector{Val{1}}`, which is the type of no value here. The written result type of the method, or its body without a result, says what the call gives without a look at the arguments.
@testset "a call of a method with an argument that has no layout is blocked by the method, in both servers" begin
    refused = "is not in the language yet: step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs.md gives it"
    forms = [("count_down(values::Vector{Val{1}}, count::Int)::Bool", "count == 0 || count_down(values, count - 1)", "count_down(Val[], 1)", "Val{1}"),
             ("measure(values::Vector{Val{1}})::Int", "1", "measure(Val[]) == 1", "Val{1}"),
             ("measure(values::Vector{Val{1}})", "", "measure(Val[]) === nothing", "Val{1}"),
             ("measure(values::Vector{Val{1}}, count::Int = 1)::Int", "count", "measure(Val[]) == 1", "Val{1}"),
             ("measure(values::Vector{Val{1}}; count::Int = 1)::Int", "count", "measure(Val[]; count = 2) == 2", "Val{1}"),
             ("measure(values::Vector{Val{1}}, other::T)::Int where {T}", "1", "measure(Val[], 2) == 1", "Val{1}"),
             # Each method of `isequal` with two values gives a `Bool`, and an argument without a layout still blocks the call.
             ("Base.isequal(box::Box, type::Type{Int})::Bool", "false", "!isequal(Box(1), Int)", "Type{Int}")]
    for (head, value, call, type) in forms
        with_both_servers() do ask
            body = value == "" ? "" : "    return $value\n"
            answer = ask("set"; input = "struct Box\n    size::Int\nend\nfunction $head\n$(body)end\nfunction test_call()\n    return $call\nend\nfunction test_other()\n    return true\nend")
            @test (head, contains(answer, "\"line\": 1, \"message\": \"the type $type $refused\"}")) == (head, true)
            @test (head, contains(answer, "\"passed\": 1, \"problems\": [], \"blocked\": [{\"test\": \"test_call()\", ")) == (head, true)
        end
    end
end

# The call selects the general code of the constructor, `new Row(Any) where {*}`.
@testset "a call that can select the constructor of a struct with type parameters and an error is blocked by the struct, in both servers" begin
    row = "struct Row{T} <: Shape\n    item::T\nend\nfunction make_row(value)\n    return Row(value)\nend\n"
    test = "function test_row()\n    make_row(1)\n    return true\nend\n"
    faults = "\"errors\": [{\"slot\": \"Row\", \"line\": 1, \"message\": \"there is no abstract type Shape\"}], \"blocked_count\": "
    with_both_servers() do ask
        @test contains(ask("set"; input = row), faults * "1, ")
        @test contains(ask("set"; input = test), faults * "2, ")
        @test endswith(ask("show", "make_row"), "\"errors\": [], \"blocked_by\": [\"Row\"]}\n")
        @test contains(ask("set"; input = "abstract type Shape end"), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1, ")
        @test contains(ask("delete", "Shape"), r"\"errors\": \[{\"slot\": \"Row\", \"line\": 1, \"message\": \"Shape\S* was deleted\"}\], \"blocked_count\": 2, ")
    end
end

# The call selects the constructor that takes each number of values, `rest Row{Int}(Any, Vararg{Any,1})`.
@testset "a call with a list that can select a constructor of a struct with an error is blocked by the struct, in both servers" begin
    row = "struct Row{T} <: Shape\n    item::T\nend\nfunction Row{Int}(item, others...)\n    return Row(length(others))\nend\n"
    test = "function get_open(value)::Any\n    return value\nend\nfunction count_row(items::Vector{Int})\n    return Row{Int}(get_open(1), 2).item + Row{Int}(items...).item\nend\n" *
           "function test_row()\n    return count_row([1, 2, 3]) == 3\nend\n"
    with_both_servers() do ask
        @test contains(ask("set", "--all"; input = row * test), "\"errors\": [{\"slot\": \"Row\", \"line\": 1, \"message\": \"there is no abstract type Shape\"}], \"blocked_count\": 3, ")
        @test endswith(ask("show", "count_row"), "\"errors\": [], \"blocked_by\": [\"Row\"]}\n")
        @test contains(ask("set"; input = "abstract type Shape end"), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1, ")
        @test contains(ask("delete", "Shape"), "\"blocked_count\": 3, ")
    end
end

# A struct can name a type with an error, because its field needs only the name of the type. The limit and the type above of such a type can be no type of the program.
@testset "a struct has a field of a type with type parameters whose limit or whose type above is wrong, in both servers" begin
    refused = "the type Val{:dark} is not in the language yet: step 4 of plan/pending/a-call-selects-its-method-when-the-program-runs.md gives it"
    absent_type = "there is no type Absent"
    # The name of each type gets the number of its form behind it.
    forms = ["abstract type Shape{T<:Absent} end" => absent_type,
             "abstract type Shape{T<:find_size} end" => "find_size is no type",
             "abstract type Shape{T<:Val{:dark}} end" => refused,
             "abstract type Shape{S,T<:Vector{Val{:dark}}} end" => refused,
             "abstract type Shape{T<:Union{Absent,Int}} end" => absent_type,
             "abstract type Shape{T<:Shape{Absent}} end" => absent_type,
             "struct Shape{T<:Absent}\n    value::T\nend" => absent_type,
             "struct Shape{T<:Val{:dark}}\n    value::T\nend" => refused,
             "mutable struct Shape{S,T<:Val{:dark}}\n    first::S\n    values::Vector{T}\nend" => refused,
             "struct Shape{T<:Absent} <: Parent{T}\n    value::T\nend" => absent_type,
             "mutable struct Shape{T<:Val{:dark}} <: Parent{T}\n    value::T\nend" => refused,
             "abstract type Shape <: Parent{Absent} end" => absent_type,
             "abstract type Shape{T} <: Parent{Val{:dark}} end" => refused,
             "abstract type Shape <: AbstractVector{Absent} end" => absent_type,
             "abstract type Shape <: NumberParent{String} end" => "T of NumberParent takes only a type below Number, and not String"]
    program = "abstract type Parent{T} end\nabstract type NumberParent{T<:Number} end\nfunction find_size()\n    return 1\nend\nfunction hide(value)::Any\n    return value\nend\n" *
              join("$(replace(shape, "Shape" => "Shape$index"))\nstruct Item$index\n    shape::Shape$index\nend\nfunction test_item_$index()\n    return !(hide(1) isa Item$index)\nend\n"
                   for (index, (shape, _)) in enumerate(forms))
    with_both_servers() do ask
        answer = ask("set", "--all"; input = program)
        for (index, (shape, message)) in enumerate(forms)
            @test (shape, contains(answer, "{\"slot\": \"Shape$index\", \"line\": 1, \"message\": \"$message\"}")) == (shape, true)
        end
        @test count("\"message\": ", answer) == length(forms)
        @test contains(answer, "\"blocked_count\": 0, \"tests\": {\"passed\": $(length(forms)), \"problems\": [], \"blocked\": []")
        # A method for the call of its values is blocked by the struct.
        @test contains(ask("set"; input = "function (shape::Shape8)(count::Int)\n    return count\nend"), "\"blocked_count\": 1, \"tests\": {\"passed\": $(length(forms)), ")
    end
end

# A server answers the questions of an earlier program again, also when no definition names the struct any more.
@testset "an edit gives a type parameter a wrong limit after a run used the description of the struct, in both servers" begin
    program = "struct Shape{T<:limit}\n    value::T\nend\nstruct Item\n    shape::Shape\nend\nfunction hide(value)::Any\n    return value\nend\nfunction test_item()\n    return !(hide(1) isa Item)\nend\n"
    with_both_servers() do ask
        @test contains(ask("set"; input = "const limit = Number\n" * program), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1, ")
        for thing in ("", "test_item", "Item")
            thing == "" || @test contains(ask("delete", thing), "\"errors\": [], ")
            @test contains(ask("set"; input = "const limit = 0"), "\"message\": \"limit is no type\"}], \"blocked_count\": 0, ")
            @test count("the type Val{:dark} is not in the language yet", ask("set"; input = "const limit = Val{:dark}")) == 1
            @test contains(ask("set"; input = "const limit = Integer"), "\"errors\": [], \"blocked_count\": 0, ")
        end
    end
end

@testset "a call that fits two methods with its default value gives an error in the method with this value, in both servers" begin
    methods = "abstract type Shape end\nstruct Box <: Shape\n    size::Int\nend\nfunction measure(shape::Box, count::Int = 2, scale::Any = 1; mark::Int = 3)\n    return mark\nend\n" *
              "function measure(shape::Shape, count::Int, scale::Int; mark::Int = 3)\n    return mark\nend\n"
    error(names) = "\"line\": 1, \"message\": \"without $names: the call measure(Box, Int, Int) fits measure("
    with_both_servers() do ask
        # Without a call that leaves out the scale, both methods are good.
        @test contains(ask("set"; input = methods), "\"errors\": [], \"blocked_count\": 0, ")
        for (call, names) in (("measure(shape)", "count and scale"), ("measure(shape, 1)", "scale"), ("measure(shape, 1; mark = 4)", "scale"))
            answer = ask("set"; input = "function label(shape::Box)\n    return $call\nend")
            @test contains(answer, "\"errors\": [{\"slot\": \"measure(Box, Int, Any)\", $(error(names))")
            @test contains(answer, "\"}], \"blocked_count\": 1, ")
            @test contains(ask("show", "measure(Box, Int, Any)"), "\"errors\": [{$(error(names))")
            @test contains(ask("show", "measure(Shape, Int, Int)"), "\"errors\": []")
            @test contains(ask("show", "label"), "\"errors\": [], \"blocked_by\": [\"measure(Box, Int, Any)\"]")
        end
        @test contains(ask("set"; input = "function label(shape::Box)\n    return measure(shape, 1, true)\nend"), "\"errors\": [], \"blocked_count\": 0, ")
        @test contains(ask("show", "measure(Box, Int, Any)"), "\"errors\": []")
    end
end

# The check of `use_size` and of `use_items` stops at the call of `find_size`, so it does not ask for the result types of the calls after it, and none of the two has code.
@testset "the errors and the warnings of an exact code do not wait for the repair of another definition that blocks its caller, in both servers" begin
    program = """
        struct Box
            size::Int
        end
        function find_size()
            return find_nothing()
        end
        function read_size(box::T) where {T}
            return box.width
        end
        function measure(box::T, scale::Int = 1) where {T}
            return measure(box)
        end
        function use_size()
            size = find_size()
            return read_size(Box(1))
        end
        function use_items()
            size = find_size()
            return measure(Box(1))
        end
        """
    warning(field) = "{\"slot\": \"use_size()\", \"line\": 3, \"message\": \"read_size(T) with T = Box, line 2: Box has no field $field, so the run stops there\"}"
    error = "\"message\": \"with T = Box: measure(Any) calls itself"
    with_both_servers() do ask
        answer = ask("set"; input = program)
        @test contains(answer, warning("width")) && contains(answer, error) && contains(answer, "there is no function or struct find_nothing")
        # An edit of the method gives its exact code another warning, while the caller keeps its answer.
        answer = ask("set"; input = "function read_size(box::T) where {T}\n    return box.height\nend")
        @test contains(answer, warning("height")) && !contains(answer, "no field width") && contains(answer, error)
        # Without the calls, the exact codes have no errors and no warnings.
        answer = ask("set"; input = "function use_size()\n    size = find_size()\n    return 1\nend\nfunction use_items()\n    size = find_size()\n    return 1\nend")
        @test !contains(answer, "\"warnings\"") && !contains(answer, error)
        # The repair of the definition that blocks the callers brings nothing new.
        answer = ask("set"; input = program)
        @test contains(answer, warning("width")) && contains(answer, error)
        answer = ask("set"; input = "function find_size()\n    return 1\nend")
        @test contains(answer, warning("width")) && contains(answer, error) && !contains(answer, "find_nothing")
    end
end

# A call of a function as a value names no method, so no answer about the caller names the general code. The list of the errors and the count of the blocked functions follow the same calls.
@testset "an error in a method with a type parameter that the program calls only as a value stands in the method" begin
    write_program(call, result) = """
        function apply(action, x)
            return action(x)
        end
        struct Holder
            action::Any
        end
        function fail(size)
            return missing_number
        end
        function count_down(size::T) where {T}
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
    for call in ("apply(count_down, size)", "Holder(count_down).action(size)"), (result, message) in ("count_down(size - 1)" => "count_down(Any) calls itself and has no written result type", "fail(size)" => "missing_number")
        @testset "$call, $result" begin
            with_new_server(mktempdir()) do send
                answer = last(send("set", "main", "--all"; input = write_program(call, result)))
                @test contains(answer, message) && contains(answer, "\"blocked\": [{\"test\": \"test_go()\"")
                blocked_count = match(r"\"blocked_count\": \d+", answer).match
                # A branch and an edit of another function show the same as the first edit.
                send("branch", "other", "main")
                for branch in ("main", "other")
                    tests = last(send("test", branch, "--all"))
                    @test contains(tests, "\"blocked\": [{\"test\": \"test_go()\", \"error_in\": ") && !contains(tests, "a fault in the server")
                end
                answer = last(send("set", "other", "--all"; input = "function other()\n    return 1\nend\n"))
                @test contains(answer, message) && contains(answer, blocked_count)
                # With the error away, the test runs.
                answer = last(send("set", "other", "--all"; input = "function count_down(size::T) where {T}\n    return 1\nend\nfunction fail(size)\n    return 1\nend\n"))
                @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 1")
            end
        end
    end
end

# A call can reach a function as a value only when the value gets into an open place, also inside another value or as the result of a function that gets there. A program that only has the
# value runs, although the general code has an error. An edit from one form to the other leaves the general code in the store.
@testset "the general code of a function as a value blocks only the functions that can reach it, in both servers" begin
    program = """
        function apply(action, x)
            return action(x)
        end
        struct Holder
            action::Any
        end
        struct Keeper{F}
            action::F
        end
        struct Counter
            step::Int
        end
        function (counter::Counter)(size::T) where {T}
            if size < 1
                return 1
            end
            return counter(size - counter.step)
        end
        function count_down(size::T) where {T}
            if size < 1
                return 1
            end
            return count_down(size - 1)
        end
        function make()
            return count_down
        end
        function hold(action::F) where {F}
            return Holder(action)
        end
        """
    write_go(line) = "function go(size::Int)::Int\n    $line\n    return 1\nend\nfunction test_go()\n    return go(3) == 1\nend\n"
    reached = ("apply(count_down, size)", "Holder(count_down)", "Any[(count_down, 1)]", "[count_down]", "string((count_down, 1))", "Holder(() -> count_down)", "(() -> Holder(count_down))()", "Holder(make())", "Holder(make)",
               "hold(count_down)", "Holder(Keeper(count_down))", "Holder((action = count_down, size = 1))", "Holder(Counter(1))", "string(Counter(1))")
    unreached = ("count_down", "(count_down, 1)", "(() -> count_down)()", "() -> Holder(count_down)", "make()", "Keeper(count_down).action", "(action = count_down, size = 1)", "count_down === make", "Counter(1)")
    for (forms, can_reach) in (reached => true, unreached => false), form in forms
        @testset "$form" begin
            with_both_servers() do ask
                for (text, is_blocked) in (program * write_go("value = $form") => can_reach, write_go("value = count_down") => false, write_go("value = $form") => can_reach)
                    answer = ask("set", "--all"; input = text)
                    @test contains(answer, "calls itself and has no written result type") == is_blocked
                    @test contains(answer, "\"errors\": [], \"blocked_count\": 0") != is_blocked
                    @test contains(ask("test", "--all"), is_blocked ? "\"blocked\": [{\"test\": \"test_go()\"" : "\"passed\": 1")
                end
            end
        end
    end
end

# The error is in the code for an `Int`, which only a call with an `Int` runs.
@testset "an error in an exact code blocks no function that has the function only as a value, in both servers" begin
    with_both_servers() do ask
        answer = ask("set", "--all"; input = """
            function count_down(size::T) where {T}
                if size < 1
                    return 1
                end
                return count_down(size - 1)
            end
            function make()
                return count_down
            end
            function test_value()
                return make() === count_down
            end
            function test_call()
                return count_down(3) == 1
            end
            """)
        @test contains(answer, "with T = Int: count_down(Any) calls itself and has no written result type") && contains(answer, "\"blocked_count\": 1,")
        @test contains(answer, "\"passed\": 1, \"problems\": [], \"blocked\": [{\"test\": \"test_call()\"")
    end
end

# No function names these codes: a method that the run selects gives the value, the run makes its type, or the run changes a value for a place. The check asks for no code of such a call, so it
# must find the error of the general code by the types and by the methods.
@testset "an error behind a call that the run selects is there after the edit, in both servers" begin
    loop = "    if size < 1\n        return 1\n    end\n"
    types = """
        abstract type Counted end
        struct Counter <: Counted
            step::Int
        end
        struct Keeper{K} <: Counted
            step::K
        end
        struct Place
            size::Int
        end
        mutable struct Row
            place::Place
        end
        function open_it(x)::Any
            return x
        end
        function make(x::String)
            return 2
        end
        """
    call(type, parameters) = "function (counter::$type)(size::T) where {$parameters}\n$loop    return counter(size - 1)\nend\n"
    change = "function Base.convert(::Type{Place}, size::T) where {T<:Integer}\n    return convert(Place, size)\nend\n"
    make(value) = "function make(x::T) where {T}\n    return $value\nend\n"
    get_made = "value = make(open_it(1))"
    forms = [(make("Counter(1)"), get_made, call("Counter", "T")), (make("[(Counter(1), x)]"), get_made, call("Counter", "T")), (make("Keeper(1)"), get_made, call("Keeper{K}", "K,T")),
             (make("Keeper{T}(x)"), get_made, call("Keeper{K}", "K,T")), (make("Keeper{T}(x)"), get_made, call("Counted", "T")), ("", "row = Row(open_it(1))", change),
             ("", "row = open_it(Row(Place(1)))\n    row.place = open_it(1)", change), ("", "places = open_it(Place[])\n    push!(places, open_it(1))", change),
             ("", "places = open_it(Place[Place(1)])\n    places[1] = open_it(1)", change)]
    # The body of a closure puts the struct into an open place: as its result, as an item, in a variable of the method, and as a default value. No answer about the method names these places.
    append!(forms, [(maker, "action = open_it($closure)", call("Counter", "T")) for (maker, closure) in (
        "" => "() -> Counter(1)", "" => "() -> (Counter(1), 2)", "" => "() -> (() -> Counter(1))", "" => "(x, y = Counter(1)) -> y", make("Counter(1)") => "x -> make(x)")])
    push!(forms, ("", "items = Any[]\n    action = open_it(() -> push!(items, Counter(1)))", call("Counter", "T")))
    push!(forms, ("", "held = open_it(1)\n    action = open_it(() -> begin\n        held = Counter(1)\n        return 1\n    end)", call("Counter", "T")))
    for (maker, line, method) in forms
        start = types * maker * "function test_go()\n    $line\n    return true\nend\n"
        @testset "$maker$line, $(is_later ? "with the method in a later edit" : "in one edit")" for is_later in (false, true)
            with_both_servers() do ask
                is_later && @test contains(ask("set", "--all"; input = start), "\"program\"")
                answer = ask("set", "--all"; input = is_later ? method : start * method)
                @test contains(answer, "for a call that selects in the run: ") && contains(answer, "calls itself and has no written result type")
                @test contains(ask("test", "--all"), "\"blocked\": [{\"test\": \"test_go()\"")
            end
        end
    end
end

# The result type of these calls is `Any` without a question about the codes of the methods, so the check itself must ask for the codes of the own methods.
@testset "an error behind an own `iterate`, `getproperty` or `propertynames` of an open value is there after the edit, in both servers" begin
    write_count(result) = """
        function count_items(items::Vector{Int}, start::Int)
            return length(items) + start
        end
        function count_items(node::Node{I}, start::Int)$result where {I}
            return count_items(node.items, start + 1)
        end
        """
    types = """
        struct Node{I}
            items::I
        end
        struct Box{I}
            items::I
        end
        function find_first(value)
            for part in value
                return part
            end
            return 0
        end
        """
    iterate_box = "function Base.iterate(box::Box{I}, state::Int = 1) where {I}\n    return state > 1 ? nothing : (count_items(box.items, 0), 2)\nend\n"
    get_part = "function Base.getproperty(box::Box{I}, name::Symbol) where {I}\n    return count_items(getfield(box, :items), 0)\nend\n"
    list_names = "function Base.propertynames(box::Box{I}) where {I}\n    return (:items, count_items(box.items, 0))\nend\n"
    forms = [("iterate(value)[1]", iterate_box), ("find_first(value)", iterate_box), ("value.count", get_part), ("value.items", get_part),
             ("getproperty(value, name)", get_part), ("propertynames(value)[2]", list_names)]
    for (use, method) in forms
        start = types * "function use_it(value, name::Symbol)\n    return $use\nend\nfunction test_go()\n    return use_it(Box{Node{Vector{Int}}}(Node{Vector{Int}}([1, 2, 3])), :count) == 4\nend\n"
        @testset "$use, $(is_later ? "with the method in a later edit" : "in one edit")" for is_later in (false, true)
            with_both_servers() do ask
                is_later && ask("set", "--all"; input = start * write_count(""))
                answer = ask("set", "--all"; input = is_later ? method : start * write_count("") * method)
                @test contains(answer, "calls itself and has no written result type")
                @test contains(ask("test", "--all"), "\"blocked\": [{\"test\": \"test_go()\"")
                # With the type, the program is right.
                @test contains(ask("set", "--all"; input = write_count("::Int")), "\"errors\": []")
                @test contains(ask("test", "--all"), "\"passed\": 1")
            end
        end
    end
    # The server asks one time for the general code of the method, and the two names still give two values.
    @testset "two names of a type whose method compares the name" begin
        method = """
            function Base.getproperty(box::Box{I}, name::Symbol) where {I}
                if name === :count
                    return count_items(getfield(box, :items), 0)
                end
                return getfield(box, name)
            end
            function get_count(value)
                return value.count
            end
            function get_items(value)
                return value.items
            end
            function test_go()
                box = Box{Node{Vector{Int}}}(Node{Vector{Int}}([1, 2, 3]))
                return get_items(box).items == [1, 2, 3] && get_count(box) == 4
            end
            """
        with_both_servers() do ask
            @test contains(ask("set", "--all"; input = types * write_count("") * method), "calls itself and has no written result type")
            @test contains(ask("test", "--all"), "\"blocked\": [{\"test\": \"test_go()\"")
            @test contains(ask("set", "--all"; input = write_count("::Int")), "\"errors\": []")
            @test contains(ask("test", "--all"), "\"passed\": 1")
        end
    end
end

# The store still has the code of the method from before the edit, and no call can select it.
@testset "an edit of a method that the program uses as a value leaves no error of its old code" begin
    write_program(type) = """
        struct Row{T}
            items::Vector{T}
        end
        function get_item(row::Row{T}, place::Int = 1; shift::$type = 0) where {T}
            return row.items[place + shift]
        end
        function apply(action, x)
            return action(x)
        end
        function open_it(x)::Any
            return x
        end
        function test_value()
            return apply(get_item, open_it(Row([1, 2]))) == 1
        end
        """
    with_new_server(mktempdir()) do send
        for type in ("T", "Int")
            answer = last(send("set", "main", "--all"; input = write_program(type)))
            @test (type, contains(answer, "\"errors\": [], \"blocked_count\": 0"), contains(answer, "\"passed\": 1")) == (type, true, true)
        end
    end
end

# The general code has a result type in spite of its error, so no answer about its caller names the code.
@testset "an error in a general code that only a selection reaches stands in the method, in both servers" begin
    with_both_servers() do ask
        found = "for a call that selects in the run: "
        write_test(body) = "function test_open()\n    $body\nend\n"
        bodies = ("return get_item(open_it(Row([1, 2]))) == 1", "return get_item(open_it(Row([1, 2])), 2) == 2")
        for (index, body) in enumerate(bodies)
            text = write_test(body)
            if index == 1
                text = """
                    struct Row{T}
                        items::Vector{T}
                    end
                    function get_item(row::Row{T}, place::Int = 1)::Int where {T}
                        return row.items[place]
                    end
                    keeps(get_item, !outside_effect)
                    function open_it(value)::Any
                        return value
                    end
                    """ * text
            end
            @test (body, contains(ask("set"; input = text), found)) == (body, true)
            @test (body, contains(ask("show", "get_item(Row, Int)"), found)) == (body, true)
            @test (body, contains(ask("explain", "test_open()"), "test_open() can not run, because ")) == (body, true)
            # The store still has the general code after this edit, and nothing reaches it.
            answer = ask("set"; input = write_test("return true"))
            @test (body, contains(answer, "\"error\":"), contains(answer, found), contains(ask("show", "get_item(Row, Int)"), found)) == (body, false, false, false)
            @test (body, contains(ask("test"), "\"passed\": 1, \"problems\": []")) == (body, true)
        end
        # The method has an error of its own when the struct has no type parameter any more. A new program asks for no general code of it, and the store still has one.
        method = """
            function get_item(row::Row{T}, place::Int = 1) where {T<:Integer}
                return row.items[place]
            end
            function open_it(value)::Any
                return value
            end
            """ * write_test("chosen = open_it(get_item)\n    return get_item(open_it(Row([1, 2]))) == 1 && chosen(Row([1, 2]), 2) == 2")
        ask("set", "--whole"; input = "# group main.gl\nstruct Row{T}\n    items::Vector{T}\nend\n" * method)
        @test contains(ask("test"), "\"passed\": 1, \"problems\": []")
        plain = "struct Row\n    items::Vector{Int}\n    function Row(items::Vector{Int}, more::Int = 1)\n        return new(items)\n    end\nend\n"
        answer = ask("set", "--whole"; input = "# group main.gl\n" * plain * method)
        @test contains(answer, "Row has no type parameters") && !contains(answer, found)
    end
end

# The name is that of a definition in the list of the errors: the first one in the order of the names that the test can reach.
@testset "a blocked test names a definition with an error, in both servers" begin
    row = "struct Item\n    size::Int\nend\nstruct Row{T}\n    items::Vector{T}\nend\nfunction open_it(value)::Any\n    return value\nend\n"
    find_names(answer) = [String(found[1]) for found in eachmatch(r"\"error_in\": \"([^\"]*)\"", answer)]
    cases = [
        # The error is behind a default value of a method that calls itself and has no error.
        ("find_second(Any, Any)", """
            function find_first(x::T, y = find_second(x))::Int where {T}
                before = find_first(Item(1))
                return 1
            end
            function find_second(x::T, y = 1)::Any where {T}
                return missing_function(x)
            end
            function test_name()
                find_first(1)
                return true
            end
            """),
        # The small code that computes a default value.
        ("find_first(Any, Int)", """
            function find_first(x::T, y::Int = 1) where {T}
                before = find_first(Item(1))
                return 1
            end
            function test_name()
                find_first(1)
                return true
            end
            """),
        # A general code, which only a call that selects its method reaches.
        ("get_item(Row, Int)", """
            keeps(get_item, !outside_effect)
            function get_item(row::Row{T}, place::Int)::Int where {T}
                return row.items[place]
            end
            function test_name()
                return get_item(open_it(Row([1, 2])), 2) == 2
            end
            """),
        # Two definitions with an error. The first call is that of the second name.
        ("draw_first()", """
            function draw_first()::Int
                return lost_first
            end
            function draw_second()::Int
                return lost_second
            end
            function draw_both()
                return draw_second() + draw_first()
            end
            function test_name()
                return draw_both() == 1
            end
            """),
        # A function with an error of its own does not run, so the test does not reach the first name.
        ("draw_late()", """
            function draw_first()::Int
                return lost_first
            end
            function draw_late()::Int
                return draw_first() + lost_late
            end
            function test_name()
                return draw_late() == 1
            end
            """),
        # The error of a struct, and one of a function with a later name.
        ("Case", """
            struct Case
                size::Absent
            end
            function make_case()::Int
                return length(Case[])
            end
            function test_name()
                return make_case() + zero_of() == 1
            end
            function zero_of()::Int
                return lost_zero
            end
            """),
    ]
    for (name, text) in cases
        with_both_servers() do ask
            answer = ask("set"; input = row * text)
            @test find_names(answer) == [name] && contains(answer, "{\"slot\": \"$name\", \"line\": ")
            @test find_names(ask("test")) == [name]
        end
    end
end

# Only the run selects a method of a function that is a value, so the check itself asks for the general codes behind the value.
@testset "an error in a general code that only a function as a value reaches stands in the method, in both servers" begin
    start = """
        struct Row{T}
            items::Vector{T}
        end
        function open_it(value)::Any
            return value
        end
        """
    plain = "function get_item(row::Row{T}, place::Int = 1)::Int where {T}\n    return row.items[place]\nend\n"
    number = "function get_item(number::Int, place::Int)\n    return number\nend\n"
    line = "keeps(get_item, !outside_effect)\n"
    found = "for a call that selects in the run: "
    is_blocked(answer) = contains(answer, "\"blocked\": [{\"test\": \"test_open()\", ") && !contains(answer, "fault in the server")
    for call in ("chosen(Row([1, 2]), 2) == 2", "chosen(Row([1, 2])) == 1")
        with_both_servers() do ask
            answer = ask("set"; input = start * plain * line * "function test_open()\n    chosen = open_it(get_item)\n    return $call\nend\n")
            @test (call, contains(answer, found), contains(answer, "\"blocked_count\": 1, ")) == (call, true, true)
            @test (call, is_blocked(ask("test"))) == (call, true)
        end
    end
    # The method with type parameters comes after the function that has the value, and goes again.
    with_both_servers() do ask
        answer = ask("set"; input = start * number * line * "function test_open()\n    chosen = open_it(get_item)\n    return chosen(7, 2) == 7\nend\n")
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0, ") && contains(answer, "\"passed\": 1, ")
        answer = ask("set"; input = plain)
        @test contains(answer, found) && contains(answer, "\"blocked_count\": 1, ")
        @test is_blocked(ask("test"))
        # With an error in the method itself, the answer shows only this one. The error of the general code comes back with the repair of the method.
        answer = ask("set"; input = "function get_item(row::Row{T}, place::Int = 1)::Int where {T}\n    return find_nothing(row)\nend\n")
        @test contains(answer, "there is no function or struct find_nothing") && !contains(answer, found)
        @test contains(ask("set"; input = plain), found)
        answer = ask("delete", "get_item(Row, Int)")
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0, ") && contains(ask("test"), "\"passed\": 1, ")
    end
    # After the edit of the struct, the method has an error. The general code for the struct before can still stand in the store, and the answer about the test names the method.
    with_new_server(mktempdir()) do send
        limited = "function get_item(row::Row{T}, place::Int = 1) where {T<:AbstractString}\n    return row.items[place]\nend\n"
        send("set", "main"; input = start * limited * "function test_open()\n    chosen = open_it(get_item)\n    return chosen(Row([1, 2]), 2) == 2\nend\n")
        answer = last(send("set", "main"; input = "struct Row\n    items::Vector{Int}\nend\n"))
        @test contains(answer, "Row has no type parameters") && !contains(answer, found)
        @test contains(last(send("test", "main")), "\"blocked\": [{\"test\": \"test_open()\", \"error_in\": \"get_item(Row{<:AbstractString}, Int)\"}]")
    end
end

# A method with an error leaves the open call without a code, and the general code of its other method keeps its error. An edit that takes the last call of another code with an error away starts the
# search for the codes that the program needs.
@testset "the error of a general code stays beside a method with an error, in both servers" begin
    types = "struct Row{T}\n    items::Vector{T}\nend\nstruct Point\n    items::Int\nend\n"
    make_pair(name) = """
        function $name(value::T) where {T}
            keeps(ends)
            while value == value
            end
            return true
        end
        function use_$name(value)
            return $name(value.items)
        end
        """
    lists_error(answer, name) = contains(answer, "{\"slot\": \"$name(Any)\", \"line\": 3, \"message\": \"for a call that selects in the run: ")
    with_both_servers() do ask
        answer = ask("set"; input = types * make_pair("compare_first") * make_pair("compare_last"))
        @test lists_error(answer, "compare_first") && lists_error(answer, "compare_last")
        answer = ask("set"; input = "function compare_last(row::Row)\n    return find_nothing(row)\nend\n")
        @test contains(answer, "there is no function or struct find_nothing") && lists_error(answer, "compare_first") && lists_error(answer, "compare_last")
        answer = ask("delete", "use_compare_first(Any)")
        @test contains(answer, "there is no function or struct find_nothing") && !lists_error(answer, "compare_first") && lists_error(answer, "compare_last")
        answer = ask("delete", "compare_last(Row)")
        @test !contains(answer, "find_nothing") && lists_error(answer, "compare_last")
        @test contains(ask("delete", "use_compare_last(Any)"), "\"errors\": []")
    end
end

# No answer about a function says where it puts a value of a struct into the place of an open type, so the check walks through the descriptions of the types that the code names.
@testset "an error in a general code that only the call of a struct reaches stands in the method, in both servers" begin
    start = """
        struct Row{T}
            items::Vector{T}
        end
        struct Taker
            place::Int
        end
        struct Holder
            name::String
            taker::Taker
        end
        function open_it(value)::Any
            return value
        end
        """
    general = "function (taker::Taker)(row::Row{T})::Int where {T}\n    keeps(!outside_effect)\n    return row.items[taker.place]\nend\n"
    number = "function (taker::Taker)(number::Int)\n    return number\nend\n"
    exact = "function test_open()\n    return Taker(2)(Row([1, 2])) == 2\nend\n"
    found = "for a call that selects in the run: "
    is_blocked(answer) = contains(answer, "\"blocked\": [{\"test\": \"test_open()\", ") && !contains(answer, "fault in the server")
    is_good(answer) = contains(answer, "\"errors\": [], \"blocked_count\": 0, ") && contains(answer, "\"passed\": 1, ")
    write_test(first, call) = "function test_open()\n    chosen = $first\n    return $call(Row([1, 2])) == 2\nend\n"
    with_both_servers() do ask
        @test is_good(ask("set"; input = start * general * exact))
        for (first, call) in ("open_it(Taker(2))" => "chosen", "open_it(Holder(\"first\", Taker(2)))" => "chosen.taker", "open_it([Taker(2)])" => "chosen[1]", "() -> open_it(Taker(2))" => "chosen()")
            answer = ask("set"; input = write_test(first, call))
            @test (first, contains(answer, found), contains(answer, "\"blocked_count\": 1, ")) == (first, true, true)
            @test (first, is_blocked(ask("test"))) == (first, true)
            # The general code stands in the store now, and the exact call does not need it.
            @test (first, is_good(ask("set"; input = exact))) == (first, true)
        end
        # The function `use_it` has the value only as a default value, and it is itself only a value.
        answer = ask("set"; input = "function use_it(row, by = Taker(2))\n    return by(row)\nend\n" * write_test("open_it(use_it)", "chosen"))
        @test contains(answer, found) && is_blocked(ask("test"))
    end
    # The method with type parameters comes after the function that has the value, and goes again.
    with_both_servers() do ask
        @test is_good(ask("set"; input = start * number * "function test_open()\n    chosen = open_it(Taker(2))\n    return chosen(7) == 7\nend\n"))
        answer = ask("set"; input = general)
        @test contains(answer, found) && contains(answer, "\"blocked_count\": 1, ")
        @test is_blocked(ask("test"))
        @test is_good(ask("delete", "(::Taker)(Row)"))
    end
end

# The test needs `find_number`, which has an error, so the code of its closure is made for no run, and the check must ask for the slots that the closure calls. The method has an error too, and the
# call without `place` is a small code with an error of its own.
@testset "the errors behind the closure of a blocked function are the same in a new program and after edits, in both servers" begin
    start = """
        struct Row
            items::Vector{Int}
        end
        function get_item(row::Row{T}, place::Int = 1) where {T}
            return row.items[place]
        end
        function apply_to(number, by)
            return by(Row([1, 2]))
        end
        function test_open()
            return apply_to(find_number(), (row::Row) -> get_item(row)) == 1
        end
        """
    wrong = "function find_number()\n    return lost\nend\n"
    list_all_errors(answer) = match(r"\"errors\": \[.*?\], \"blocked_count\": \d+"s, answer).match
    # Each answer is the same in both servers.
    with_both_servers() do ask
        errors = list_all_errors(ask("set"; input = start * wrong))
        @test contains(errors, "there is no variable or constant lost") && contains(errors, "Row has no type parameters")
        ask("set"; input = "function find_number()\n    return 1\nend\n")
        @test list_all_errors(ask("set"; input = wrong)) == errors
    end
end

# The random comparison `histories` of `run-comparisons.jl` does such edits with much work.
@testset "after an edit, an older slot of a method blocks no function, and each blocked test has an error" begin
    mktempdir() do folder
        with_new_server(folder) do send
            # The struct, the method, a written result type, the calls with a keyword, and the number of the blocked tests. No other test fails.
            for (row, method, has_result, has_keyword, count) in ((1, 1, false, false, 0), (1, 2, false, false, 0), (2, 6, false, true, 8), (1, 6, false, true, 0), (2, 2, false, true, 8), (1, 7, true, true, 0),
                                                                  (2, 2, true, false, 6), (1, 18, true, false, 6), (1, 2, true, false, 0), (1, 14, true, false, 6), (1, 11, true, false, 0))
                _, answer = set_state(send, "main", RowState(row, method, has_result, has_keyword, "get_item"))
                found = read_branch(send, "main", answer)
                @test length(found.blocked) == count && isempty(found.problems) && found.blocked_count >= length(list_waiting(found))
                @test startswith(found.errors, count == 0 ? "[]" : "[{")
            end
        end
    end
end

# Only the run knows the type in the braces of `Box{V}(value)`. The first own method turns this call into a selection, and the last one that goes turns it back.
@testset "an edit adds and deletes the methods beside the constructor of a struct in both servers" begin
    with_both_servers() do ask
        answer = ask("set"; input = """
            struct Stop
                number::Int
            end
            struct Box{T}
                value::T
            end
            function hide(value)::Any
                return value
            end
            function make_box(::Type{V}, value) where {V}
                return Box{V}(value)
            end
            function show_box(type, value)
                return string(make_box(type, value).value)
            end
            function test_number()
                return show_box(hide(Float64)::Type, hide(3)) == "3.0"
            end
            function test_text()
                return show_box(hide(String)::Type, hide("a")) == "a"
            end
            function test_stop()
                return show_box(hide(Any)::Type, hide(Stop(1))) == "Stop(1)"
            end
            """)
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 3,")
        failed(answer) = [found.captures[1] for found in eachmatch(r"\{\"test\": \"(\w+)\(\)\", \"outcome\": \"(?:failed|stopped)\"", answer)]
        check_edit(tests, arguments...; options...) = @test failed(ask(arguments...; options...)) == tests
        check_edit(["test_stop"], "set"; input = "function Box{T}(value::Stop) where {T}\n    return Box{T}(\"a stop\")\nend")
        # A method for one type in the braces, which the run finds only for this type.
        check_edit(["test_number", "test_stop"], "set"; input = "function Box{Float64}(value::Int)\n    return Box{Float64}(value + 0.5)\nend")
        check_edit(["test_stop"], "delete", "Box{Float64}(Int)")
        check_edit(String[], "delete", "Box{#1}(Stop)")
        # With a method that calls `new`, the struct has no other constructor.
        check_edit(["test_number", "test_stop", "test_text"], "set"; input = "function Box{T}(value::Stop) where {T}\n    return new{T}(\"a stop\")\nend")
        check_edit(String[], "delete", "Box{#1}(Stop)")
        answer = ask("set"; input = "struct Box{T}\n    value::T\n    count::Int\nend")
        @test contains(answer, "\"message\": \"there is no Box{V}(Any); Box{V} exists as Box{V}(V, Int)\"")
        @test all(contains(answer, "{\"test\": \"$test()\", \"error_in\": \"make_box(Type, Any)\"}") for test in ("test_number", "test_stop", "test_text"))
    end
end

# The check of the closure runs again when it finds that `copy_it(plan)` never comes back. The calls behind it then have no place in the list of the calls.
@testset "a closure has calls and closures behind a call that never comes back, in both servers" begin
    program = """
        struct Plan
            size::Int
        end
        function run(work)
            return work()
        end
        function copy_inner(text::String)
            return text
        end
        function copy_it(value::T) where {T}
            return copy_inner(value)
        end
        function build(plan::Plan, count)
            return plan.size > 0
        end
        function build_named(plan::Plan; source = nothing)
            return plan.size > 0
        end
        function pick(first, second)
            return second
        end
        function start(plan::Plan)
            return true
        end
        function test_start()
            return start(Plan(1)) == true
        end
        """
    ends = Dict(
        "a call" => "before = copy_it(plan)\nreturn build(plan, 1)",
        "a call with a keyword" => "before = copy_it(plan)\nreturn build_named(plan; source = 1)",
        "an argument" => "return pick(copy_it(plan), build(plan, 1))",
        "a condition" => "if copy_it(plan)\nreturn build(plan, 1)\nend\nreturn build(plan, 2)",
        "a closure as an argument" => "before = copy_it(plan)\nreturn run(() -> build(plan, 1))",
        "the call of a closure" => "before = copy_it(plan)\ninner = () -> build(plan, 1)\nreturn inner()",
        "a closure with an argument" => "before = copy_it(plan)\ninner = other -> build(other, 1)\nreturn inner(plan)",
        "a loop" => "before = copy_it(plan)\nfor index in 1:3\nbuild(plan, index)\nend\nwhile build(plan, 1)\nbuild(plan, 2)\nend\nreturn true",
        "a try" => "before = copy_it(plan)\ntry\nbuild(plan, 1)\ncatch fault\nbuild(plan, 2)\nend\nreturn true",
        "a finally" => "try\nbefore = copy_it(plan)\nbuild(plan, 1)\nfinally\nbuild(plan, 2)\nend\nreturn true",
        "a list from a rule" => "before = copy_it(plan)\nreturn length([build(plan, index) for index in 1:3]) == 3",
        "an index" => "before = copy_it(plan)\nitems = [build(plan, 1), true]\nreturn items[length(items)]",
        "one branch" => "if plan.size == 1\nbefore = copy_it(plan)\nbuild(plan, 1)\nend\nreturn build(plan, 2)")
    with_both_servers() do ask
        @test contains(ask("set"; input = program), "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1,")
        for (name, text) in sort!(collect(ends); by = first)
            @testset "$name" begin
                answer = ask("set"; input = "function start(plan::Plan)\nreturn run() do\n$text\nend\nend")
                @test contains(answer, r"\"errors\": \[\], \"blocked_count\": 0, \"warnings\": \[{\"slot\": \"start\(Plan\)\", \"line\": [234], \"message\": \"[^\"]*there is no copy_inner\(Plan\); [^\"]*so the run stops there\"}\]")
                @test contains(answer, "\"outcome\": \"stopped\", \"exception\": \"MethodError\"")
            end
        end
    end
end

@testset "a method whose braces do not fit gives its error, and its caller waits for it" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                struct Row
                    items::Vector{Int}
                end

                function get_item(row::Row{T}, place::Int)::Int where {T}
                    return row.items[place]
                end

                function test_item()
                    return get_item(Row([1, 2]), 2) == 2
                end
                """)
            @test code == 0 && contains(answer, "\"errors\": [{\"slot\": \"get_item(Row, Int)\", \"line\": 1, \"message\": \"Row has no type parameters, so nothing stands in braces behind it\"}]")
            @test contains(answer, "\"blocked\": [{\"test\": \"test_item()\"")
            code, answer = send("set", "main"; input = "function get_item(row::Row, place::Int)::Int\n    return row.items[place]\nend")
            @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 1")
            # The type is a member of a union, and the body has an error of its own for each type.
            for type in ("Union{Nothing,Row{T}}", "Union{Nothing,Tuple{Row{T},Int}}")
                value = contains(type, "Tuple") ? "(Row([1]), 1)" : "Row([1])"
                code, answer = send("set", "main"; input = """
                    function find_item(row::$type, other::S)::Int where {T,S}
                        return missing_function(other)
                    end

                    function test_find()
                        return find_item($value, 1) == 1
                    end
                    """)
                @test code == 0 && contains(answer, "Row has no type parameters, so nothing stands in braces behind it")
                @test contains(answer, "\"blocked\": [{\"test\": \"test_find()\"")
            end
        end
    end
end

# Such a method has no code of its body, because no call gives its type parameters their types.
@testset "the facts of a method with keywords and type parameters that no call reaches are unknown" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                struct Range
                    low::Int
                    high::Int
                end

                maintains(Range, range -> range.low <= range.high)

                function move_range(range::Range, step::T; count::Int = 1) where {T}
                    return Range(range.low + count, range.high)
                end

                function pick(value::T; other::T) where {T}
                    return other
                end
                """)
            @test code == 0 && contains(answer, "\"errors\": []")
            for name in ("pick", "move_range")
                code, answer = send("explain", "main", name, "--facts")
                @test code == 0 && contains(answer, "\"step\": \"has type parameters, and no call gives them types\"") && !contains(answer, "can_break")
            end
            # The answer about the struct asks each method that uses it.
            code, answer = send("explain", "main", "Range", "--facts")
            @test code == 0 && startswith(answer, "{\"conditions\": [{\"condition\": \"maintains(Range)\", \"can_break\": []}]")
            # The exact code of a call has its keywords in its slot.
            send("set", "main"; input = "function test_move()\n    return move_range(Range(1, 3), 2).low == 2\nend")
            step = "\"line\": 2, \"step\": \"makes a value of the type Range\"}"
            code, answer = send("explain", "main", "Range", "--facts")
            @test code == 0 && contains(answer, "\"can_break\": [{\"method\": \"move_range(Range, Any; count::Int) where {Int}\", $step, {\"method\": \"test_move()\", $step]")
            code, answer = send("explain", "main", "move_range", "--facts")
            @test code == 0 && contains(answer, "\"can_break\": [{\"condition\": \"maintains(Range)\", $step]")
        end
    end
end
