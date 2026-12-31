# The open arenas: `run_in_arena`, `make_beside`, `place_beside`, `search_arena` and `set_search_limit!`. A program gives the same results as in stock Julia, where a block is the call of its function.

load_helpers("Example", "LanguageRun", "LanguageText")

const ARENA_TEXT = TEXT_FUNCTIONS * """
    struct Pair3
        first::String
        second::Any
        number::Int
    end
    mutable struct Item
        name::String
        next::Union{Item, Nothing}
        value::Any
        parts::Vector{String}
        pair::Pair3
    end
    mutable struct Box{T}
        value::T
    end
    struct Holder{F}
        call::F
    end
    struct TooLate <: Exception
        name::String
    end
    const DEPTH = ScopedValue{Any}("none")
    function make_text(text::String, number::Int)
        return string(text, "-", number)
    end
    function make_item(text::String)
        return Item(text, nothing, 0, String[], Pair3(text, 1, 2))
    end
    function show_value(value)
        if value isa String
            return value
        elseif value isa Int
            return string(value)
        elseif value isa Vector{String}
            return join_texts(value, "+")
        elseif value isa Item
            return value.name
        elseif value === nothing
            return "nothing"
        end
        return "other"
    end
    function fill_memory(count::Int)
        total = 0
        for number in 1:count
            total = total + length([number, number + 1])
        end
        return total
    end
    function show_item(item::Item)
        return string(item.name, " ", show_value(item.next), " ", show_value(item.value), " ", join_texts(item.parts, ","), " ", item.pair.first, item.pair.number)
    end
    function run_empty(text::String)
        run_in_arena() do
            fill_memory(100)
        end
        return text
    end
    function run_plain_result(text::String)
        count = run_in_arena(() -> fill_memory(ncodeunits(text) + 5))
        return string(count, run_in_arena(() -> 1.5; search_after = 1000), run_in_arena(() -> true))
    end
    function run_text_result(text::String)
        name = run_in_arena() do
            fill_memory(1000)
            return make_text(text, 7)
        end
        other = run_in_arena(() -> text)
        fill_memory(1000)
        return string(name, other)
    end
    function run_struct_result(text::String)
        pair = run_in_arena(() -> Pair3(make_text(text, 1), make_text(text, 2), 3))
        both = run_in_arena(() -> (make_text(text, 4), [make_text(text, 5)]))
        fill_memory(1000)
        return string(pair.first, show_value(pair.second), pair.number, both[1], both[2][1])
    end
    function run_open_result(text::String)
        value = run_in_arena() do
            ncodeunits(text) > 1 && return make_text(text, 1)
            ncodeunits(text) > 0 && return 5
            return nothing
        end
        fill_memory(1000)
        return show_value(value)
    end
    function run_graph_result(text::String)
        item = run_in_arena() do
            first = make_item(make_text(text, 1))
            second = make_item(make_text(text, 2))
            first.next = second
            second.next = first
            push!(second.parts, make_text(text, 3))
            first.value = second.parts
            return first
        end
        fill_memory(1000)
        next = item.next
        next === nothing && return "bad"
        push!(next.parts, "more")
        return string(show_item(item), show_item(next), next.next === item)
    end
    function run_write_field(text::String)
        old = make_item(text)
        run_in_arena() do
            old.name = make_text(text, 1)
            old.value = make_text(text, 2)
            old.pair = Pair3(make_text(text, 3), make_text(text, 4), 5)
            fill_memory(1000)
        end
        fill_memory(1000)
        return string(show_item(old), show_value(old.pair.second))
    end
    function run_write_joined(text::String)
        old = make_item(text)
        run_in_arena() do
            new = make_item(make_text(text, 1))
            old.next = new
            old.value = new.parts
            fill_memory(1000)
            push!(new.parts, make_text(text, 2))
        end
        fill_memory(1000)
        return show_item(old)
    end
    function run_write_element(text::String)
        names = [text, text]
        pairs = [Pair3(text, 1, 1)]
        values = Any[1, 2]
        boxes = [Box("a")]
        run_in_arena() do
            names[1] = make_text(text, 1)
            pairs[1] = Pair3(make_text(text, 2), make_text(text, 3), 9)
            values[2] = make_text(text, 4)
            boxes[1] = Box(make_text(text, 5))
            for number in 1:20
                push!(names, make_text(text, number))
            end
            fill_memory(1000)
        end
        fill_memory(1000)
        return string(join_texts(names, " "), pairs[1].first, show_value(pairs[1].second), show_value(values[2]), boxes[1].value)
    end
    function run_shared_variable(text::String)
        name = text
        parts = String[]
        function change()
            name = make_text(name, 1)
            parts = [name]
            return nothing
        end
        run_in_arena() do
            change()
            fill_memory(1000)
            name = make_text(name, 2)
        end
        fill_memory(1000)
        return string(name, parts[1])
    end
    function run_closure(text::String)
        call = run_in_arena() do
            name = make_text(text, 1)
            parts = [name]
            return () -> string(name, parts[1])
        end
        holders = Any[]
        run_in_arena() do
            name = make_text(text, 2)
            holder = Holder(() -> name)
            push!(holders, holder)
            fill_memory(1000)
        end
        fill_memory(1000)
        return string(call(), length(holders))
    end
    function run_nested(text::String)
        old = make_item(text)
        name = run_in_arena() do
            middle = make_item(make_text(text, 1))
            inner = run_in_arena() do
                old.name = make_text(text, 2)
                middle.name = make_text(text, 3)
                middle.next = make_item(make_text(text, 4))
                fill_memory(100)
                return make_text(text, 5)
            end
            fill_memory(1000)
            next = middle.next
            next === nothing && return "bad"
            return string(inner, middle.name, next.name)
        end
        fill_memory(1000)
        return string(name, show_item(old))
    end
    function run_beside(text::String)
        old = make_item(text)
        run_in_arena() do
            name = make_text(text, 1)
            made = make_beside(old) do
                item = make_item(name)
                push!(item.parts, make_text(text, 2))
                item.value = [make_text(text, 3)]
                return item
            end
            old.next = made
            old.parts = place_beside(old, [make_text(name, 4), name])
            fill_memory(1000)
        end
        fill_memory(1000)
        next = old.next
        next === nothing && return "bad"
        return string(show_item(old), show_item(next))
    end
    function run_search(text::String)
        old = make_item(text)
        name = run_in_arena(; search_after = 100000) do
            item = make_item(make_text(text, 1))
            for number in 1:3
                fill_memory(3000)
                search_arena()
                push!(item.parts, make_text(text, number))
            end
            old.next = item
            search_arena()
            return item.name
        end
        search_arena()
        return string(name, show_item(old))
    end
    function run_exception(text::String)
        names = String[]
        for number in 1:3
            try
                run_in_arena() do
                    run_in_arena() do
                        fill_memory(100)
                        number == 1 && throw(TooLate(make_text(text, number)))
                        number == 2 && push!(names, string([1, 2][number + 1]))
                    end
                    push!(names, make_text(text, number))
                end
            catch exception
                fill_memory(1000)
                if exception isa TooLate
                    push!(names, exception.name)
                elseif exception isa BoundsError
                    push!(names, "bounds")
                end
            finally
                push!(names, "f")
            end
        end
        return join_texts(names, " ")
    end
    function run_scoped(text::String)
        value = run_in_arena() do
            return with(DEPTH => make_text(text, 1)) do
                return run_in_arena() do
                    fill_memory(100)
                    return DEPTH[]
                end
            end
        end
        fill_memory(1000)
        return show_value(value)
    end
    function run_tasks(text::String)
        names = String[]
        tasks = Task[]
        run_in_arena() do
            prefix = make_text(text, 1)
            for number in 1:4
                push!(tasks, @async run_in_arena() do
                    name = make_text(prefix, number)
                    yield()
                    fill_memory(500)
                    push!(names, name)
                    yield()
                    return [name]
                end)
            end
            fill_memory(1000)
            yield()
        end
        fill_memory(1000)
        for task in tasks
            parts = fetch(task)
            parts isa Vector{String} && push!(names, parts[1])
        end
        return join_texts(names, " ")
    end
    function run_task_in_beside(text::String)
        old = make_item(text)
        run_in_arena() do
            part = make_item(make_text(text, 1))
            old.next = make_beside(old) do
                held = Item("h", part, [part.name], [part.name], Pair3("p", part, 1))
                task = @async begin
                    GC.gc()
                    fill_memory(100)
                end
                wait(task)
                return Item("g", held, held, String[], Pair3("q", held, 2))
            end
            fill_memory(100)
        end
        fill_memory(1000)
        made = old.next
        if made === nothing
            return "none"
        end
        value = made.value
        if value isa Item
            return string(show_item(made), " ", show_item(value), " ", show_value(value.pair.second))
        end
        return "other"
    end
    function run_late_task(text::String)
        names = String[]
        run_in_arena() do
            item = make_item(make_text(text, 1))
            @async begin
                yield()
                fill_memory(100)
                push!(names, make_text(item.name, 2))
            end
            fill_memory(100)
        end
        fill_memory(1000)
        while length(names) == 0
            yield()
        end
        return names[1]
    end
    function run_weak(text::String)
        old = make_item(text)
        weak = run_in_arena() do
            item = make_item(make_text(text, 1))
            old.next = item
            fill_memory(1000)
            return WeakRef(item)
        end
        return show_value(weak.value)
    end
    function run_large(text::String)
        numbers = run_in_arena() do
            made = Int[]
            for number in 1:50000
                push!(made, number)
            end
            return made
        end
        lines = String[]
        run_in_arena() do
            parts = String[]
            for number in 1:3000
                push!(parts, make_text(text, number))
            end
            line = join_texts(parts, ",")
            push!(lines, line)
            push!(lines, line)
            fill_memory(1000)
        end
        fill_memory(1000)
        return string(length(numbers), " ", numbers[50000], " ", ncodeunits(lines[1]), lines[1] == lines[2])
    end
    function run_limit(text::String)
        set_search_limit!(1000000)
        fill_memory(1000)
        set_search_limit!(0)
        return text
    end
    function run_method(text::String)
        old = make_item(text)
        run_in_arena(fill_some)
        return string(make_beside(fill_some, old), place_beside(5, make_text(text, 1)), make_beside(() -> 1, 2))
    end
    function fill_some()
        return fill_memory(10)
    end
    """

const EACH_SETTING = (["GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing], ["GIULIA_SEARCH_EACH" => "1"], ["GIULIA_SEARCH_EACH" => "40"], ["GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1"], ["GIULIA_JOIN_EACH" => "1"],
                      ["GIULIA_JOIN_EACH" => "3"], ["GIULIA_ARENAS" => "0"])

@testset "a program with arenas gives the results of stock Julia" begin
    names = [String(m.captures[1]) for m in eachmatch(r"^function (run_\w+)\(text::String\)"m, ARENA_TEXT)]
    @test length(names) == 23
    calls = [name => argument for name in names for argument in ("", "a", "abc")]
    for safety_level in (1, 2)
        @test find_differences(ARENA_TEXT, calls; safety_level) == []
    end
    @test find_differences(ARENA_TEXT, calls; copy_limit = 0) == []
    for setting in EACH_SETTING
        withenv(() -> (@test (setting, find_differences(ARENA_TEXT, calls)) == (setting, [])), setting...)
    end
end

"The messages about the method `f(Int)` with a body, or those of the reader."
function find_messages(body)
    text = "struct Own\n x::Int\nend\nfunction g()\n return 1\nend\nfunction h(y::Int)\n return y\nend\nfunction f(x::Int)::Int\n $body\n return 1\nend"
    try
        return [error.message for error in check_program(make_program(text))["f(Int)"].errors]
    catch exception
        exception isa ReadException || rethrow()
        return [error.message for error in exception.errors]
    end
end

@testset "the errors of the functions of an arena" begin
    arena_form, beside_form = Compiler.RUN_IN_ARENA_FORM, Compiler.MAKE_BESIDE_FORM
    for (body, message) in (
        "y = run_in_arena()" => "`run_in_arena()`: $arena_form", "y = run_in_arena(g, 1)" => "`run_in_arena(g, 1)`: $arena_form", "y = run_in_arena(g; limit = 1)" => "`run_in_arena(g; limit = 1)`: $arena_form",
        "y = run_in_arena(h)" => "there is no h(); h exists as h(Int)", "y = run_in_arena(5)" => "a call needs a function, the value gives Int",
        "y = run_in_arena(g; search_after = 1.5)" => "the keyword search_after needs Int, the value gives Float64",
        "y = make_beside(g)" => "`make_beside(g)`: $beside_form", "y = make_beside(g, x, 1)" => "`make_beside(g, x, 1)`: $beside_form", "y = make_beside(x, g)" => "a call needs a function, x gives Int",
        "y = place_beside(x)" => "`place_beside(x)`: write `place_beside(owner, value)`", "search_arena(1)" => "`search_arena(1)`: `search_arena()` takes no value",
        "set_search_limit!()" => "`set_search_limit!()`: write `set_search_limit!(size)`", "set_search_limit!(1.5)" => "set_search_limit! needs Int, the value gives Float64",
        "y = search_arena()" => "`search_arena()`: this call gives no value", "y = set_search_limit!(1)" => "`set_search_limit!(1)`: this call gives no value",
        "y = run_in_arena" => "run_in_arena is a function of the language, which is no value; write a closure that calls it, such as `value -> run_in_arena(value)`")
        @test (body, find_messages(body)) == (body, [message])
    end
    for body in ("y = run_in_arena(g)", "run_in_arena() do\n g()\n end", "y = run_in_arena(() -> x; search_after = 5)::Int", "y = run_in_arena(search_after = x) do\n return Own(x)\n end\n y.x == 1 && return 2",
                 "y = make_beside(g, x)", "y = make_beside([1]) do\n return [x]\n end\n y[1] == 1 && return 2", "y = place_beside([1], [x])\n y[1] == 1 && return 2", "search_arena()", "set_search_limit!(x)")
        @test (body, find_messages(body)) == (body, String[])
    end
end

@testset "a broken condition of a struct in an arena keeps its value for the exception" begin
    program = compile_program(TEXT_FUNCTIONS * """
        struct Stack
            items::Vector{Int}
            count::Int
        end
        maintains(Stack, stack -> stack.count == length(stack.items))
        mutable struct List
            items::Vector{Int}
            count::Int
        end
        maintains(List, list -> list.count == length(list.items))
        function drop_stack()
            items = Stack([7, 8], 2).items
            pop!(items)
            return length(items)
        end
        function drop_list()
            list = List([7, 8], 2)
            pop!(list.items)
            return list.count
        end
        function make_garbage()
            total = 0
            for number in 1:20000
                total = total + length([number, number])
            end
            return total
        end
        function run_way(way::String)
            way == "stack" && return run_in_arena(() -> run_in_arena(drop_stack))
            way == "list" && return run_in_arena(() -> run_in_arena(drop_list))
            return fetch(@async run_in_arena(() -> run_in_arena(drop_stack)))::Int
        end
        function run_caught(way::String)
            try
                return string(run_way(way))
            catch exception
                make_garbage()
                found = exception
                if found isa TaskFailedException
                    found = found.task.exception
                end
                if found isa ConditionError
                    value = found.value
                    if value isa Stack
                        return string("stack ", value.items[1], " ", length(value.items), " ", value.count)
                    elseif value isa List
                        return string("list ", value.items[1], " ", length(value.items), " ", value.count)
                    end
                end
            end
            return "another exception"
        end
        function run_free(way::String)
            return string(run_way(way))
        end
        """; safety_level = 2)
    shown = ["stack" => "Stack([7], 2)", "list" => "List([7], 2)", "task" => "Stack([7], 2)"]
    for setting in EACH_SETTING
        caught, free = withenv(() -> (run_calls(program, ["run_caught" => way for way in ("stack", "list", "task")]), run_calls(program, ["run_free" => first(way) for way in shown])), setting...)
        @test (setting, [result.text for result in caught]) == (setting, ["stack 7 1 2", "list 7 1 2", "stack 7 1 2"])
        @test (setting, [occursin(text, result.text) for ((_, text), result) in zip(shown, free)]) == (setting, [true, true, true])
    end
end

# The first search of the common memory gives up when more than 2 MB live. Each program puts it into an arena, with the normal limits of a search.
@testset "a search that gives up keeps the values of the arenas" begin
    program = compile_program("""
        mutable struct Small
            number::Int
        end
        mutable struct Link
            number::Int
            next::Union{Link, Nothing}
        end
        mutable struct Pair2
            first::Int
            second::Int
        end
        mutable struct Node
            item::Pair2
            next::Union{Node, Nothing}
        end
        function make_garbage()
            return length(Vector{Int}(undef, 60000))
        end
        # 80 MB of dead values in the common memory.
        function fill_common(old::Vector{Small})
            for number in 1:160
                make_beside(make_garbage, old)
            end
        end
        function make_links(count::Int)
            last = nothing
            for number in 1:count
                last = Link(0, last)
            end
            return last
        end
        function count_links(link::Union{Link, Nothing})
            count = 0
            while link !== nothing
                count = count + 1
                link = link.next
            end
            return count
        end
        function make_nodes(count::Int)
            last = nothing
            for number in 1:count
                last = Node(Pair2(number, number), last)
            end
            return last
        end
        function add_fields(item::Pair2)
            return item.first + item.second
        end
        # The item of the node after `count` others. This node has another item then.
        function take_item(node::Node, count::Int, other::Pair2)
            for number in 1:count
                node = node.next::Node
            end
            item = node.item
            node.item = other
            return item
        end
        function make_small_values(old::Vector{Small})
            list = Small[]
            for number in 1:300000
                push!(list, Small(number))
            end
            fill_common(old)
            for number in 1:20000
                push!(list, Small(number))
            end
            return length(list)
        end
        function hold_links()
            first = make_links(50001)
            second = first.next
            third = second.next
            GC.gc()
            return string(count_links(first), " ", count_links(second), " ", count_links(third))
        end
        # The second arena takes the pages of the first one, whose values had other places.
        function run_next_arena(text::String)
            old = Small[]
            count = run_in_arena(() -> make_small_values(old))
            return string(count, " ", run_in_arena(hold_links))
        end
        function hold_items(old::Vector{Small})
            node = make_nodes(200000)::Node
            search_arena()
            fill_common(old)
            make_links(5000)
            other = Pair2(0, 0)
            first, second, third = take_item(node, 100000, other), take_item(node, 150001, other), take_item(node, 190002, other)
            GC.gc()
            links = make_links(400000)
            return string(add_fields(first), " ", add_fields(second), " ", add_fields(third), " ", count_links(links))
        end
        # A search of the arena comes before the one that gives up.
        function run_after_search(text::String)
            old = Small[]
            return run_in_arena(() -> hold_items(old))
        end
        """; copy_limit = 0)
    normal_limits = ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => nothing)
    for setting in (("GIULIA_CHECK_MEMORY" => nothing,), ("GIULIA_CHECK_MEMORY" => "1",), ("GIULIA_ARENAS" => "0",)),
        (name, shown) in ("run_next_arena" => "320000 50001 50000 49999", "run_after_search" => "200000 99998 19996 400000")
        # The first program ends the run process when the search finds an old mark, so each program has a process of its own.
        @test (setting, name, withenv(() -> only(run_calls(program, [name => ""])).text, normal_limits..., setting...)) == (setting, name, shown)
    end
end

@testset "only a program that calls `run_in_arena` has the checks of the writes" begin
    text = "mutable struct Item\n value::Any\nend\nfunction f(item::Item, other::Item)\n item.value = place_beside(item, other)\n return nothing\nend\nfunction g()\n return 1\nend\n"
    read_code_of(program) = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, "f(Item, Item)")).text
    plain_code = read_code_of(ask_about(text))
    @test !occursin("call", plain_code)
    for other in ("function h()\n # run_in_arena(g)\n return \"run_in_arena(g)\"\nend", "function h(item::Item)\n search_arena()\n return make_beside(g, item)\nend")
        @test (other, read_code_of(ask_about(text * other)) == plain_code) == (other, true)
    end
    program = ask_about(text * "function h()\n return run_in_arena(g)\nend")
    checked_code = read_code_of(program)
    @test occursin("@keep_reference", checked_code)
    slot = Compiler.get_number!(program.names, "h()")
    Compiler.set_definition!(program, slot, "function h()\n return 5 + run_in_arena(() -> 7)\nend")
    Compiler.update_program!(program)
    @test read_code_of(program) == checked_code
    Compiler.set_definition!(program, slot, "function h()\n return 5\nend")
    Compiler.update_program!(program)
    @test read_code_of(program) == plain_code
end

@testset "the compiler knows what a block of an arena can do" begin
    for (word, body, reason) in (
        ("ends", "y = run_in_arena(g)", nothing), ("throws_nothing", "y = run_in_arena(g)", nothing), ("reads_only", "y = run_in_arena(g)", nothing), ("same_result", "y = run_in_arena(() -> h(x); search_after = 5)", nothing),
        ("reads_only", "y = [1]\n run_in_arena(() -> push!(y, 2))", nothing), ("throws_nothing", "y = run_in_arena(() -> div(1, x))", "this call can throw an exception: Closure {1, f(Int)}() can throw `DivideError`"),
        ("makes_nothing", "y = make_beside(g, x)", nothing), ("makes_nothing", "y = place_beside(x, [1])", "this makes a value of the type `Vector{Int}`"), ("reads_only", "search_arena()", "`search_arena` changes the memory of the run"),
        ("no_outside_effect", "search_arena()\n set_search_limit!(5)", nothing), ("throws_nothing", "search_arena()", nothing), ("throws_nothing", "set_search_limit!(x)", "this can throw `ArgumentError`"))
        @test (word, body, find_messages("keeps($word)\n $body")) == (word, body, reason === nothing ? [] : ["`f(Int)` keeps `$word`, and $reason"])
    end
end
