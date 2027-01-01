# The loop over a value of the program, which calls `iterate`. Each program runs in Giulia and in stock Julia, and both give the same text.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const COLLECTIONS = """
    struct Stack
        values::Vector{Int}
    end
    function Base.iterate(items::Stack, state::Int = 1)
        if state > length(items.values)
            return nothing
        end
        return (items.values[state], state + 1)
    end
    # Each element is a pair, and the first method calls the second one.
    struct Pairs
        last::Int
    end
    function Base.iterate(items::Pairs)
        return iterate(items, 1)
    end
    function Base.iterate(items::Pairs, state::Int)
        if state > items.last
            return nothing
        end
        return ((state, string(state)), state + 1)
    end
    # The state is the rest of the list.
    abstract type Link end
    struct End <: Link end
    struct Head <: Link
        value::Int
        next::Link
    end
    function Base.iterate(items::End)
        return nothing
    end
    function Base.iterate(items::Head)
        return (items.value, items.next)
    end
    function Base.iterate(items::Link, state::Link)
        return iterate(state)
    end
    mutable struct Node
        value::Int
        next::Union{Node,Nothing}
    end
    function Base.iterate(items::Node, current::Union{Node,Nothing} = items)
        if current === nothing
            return nothing
        end
        return (current, current.next)
    end
    # The state comes from the language, and its type is not in the text.
    struct Wrap{T}
        items::Vector{T}
    end
    function Base.iterate(items::Wrap{T}) where {T}
        return iterate(items.items)
    end
    function Base.iterate(items::Wrap{T}, state) where {T}
        return iterate(items.items, state)
    end
    struct TextView
        text::String
    end
    function Base.iterate(items::TextView)
        return iterate(items.text)
    end
    function Base.iterate(items::TextView, state)
        return iterate(items.text, state)
    end
    struct Endless end
    function Base.iterate(items::Endless, state::Int = 1)
        return (state, state + 1)
    end
    struct Failing
        pass::Int
    end
    function Base.iterate(items::Failing)
        if items.pass == 0
            error("no first element")
        end
        return (0, 1)
    end
    function Base.iterate(items::Failing, state::Int)
        if items.pass == state
            error("no next element")
        end
        return (state, state + 1)
    end
    struct Never end
    function Base.iterate(items::Never)::Union{Nothing,Tuple{Int,Int}}
        throw(ErrorException("never"))
    end
    function Base.iterate(items::Never, state::Int)::Union{Nothing,Tuple{Int,Int}}
        return nothing
    end
    # The elements and the states have other types in each pass.
    struct Mixed end
    function Base.iterate(items::Mixed)
        return (1, "a")
    end
    function Base.iterate(items::Mixed, state::String)
        return ("b", 2.5)
    end
    function Base.iterate(items::Mixed, state::Float64)
        return nothing
    end
    # No method takes the second state.
    struct Lost end
    function Base.iterate(items::Lost)
        return (1, 2)
    end
    function Base.iterate(items::Lost, state::Int)
        return (2, "a")
    end
    # A tuple with names, and more than two parts.
    struct Named end
    function Base.iterate(items::Named, state::Int = 1)
        if state > 3
            return nothing
        end
        return (item = 5, state = state + 1, note = "a")
    end
    # The state is `nothing`.
    struct Once
        value::Int
    end
    function Base.iterate(items::Once)
        return (items.value, nothing)
    end
    function Base.iterate(items::Once, state::Nothing)
        return nothing
    end
    # Only the run knows how many parts each tuple has.
    struct Rows
        rows::Vector{Tuple}
    end
    function Base.iterate(items::Rows, state::Int = 1)
        if state > length(items.rows)
            return nothing
        end
        return items.rows[state]
    end
    """

"The program with one function `run_<place>` for each body, in which `count` is the size of the argument."
make_loops(bodies) = COLLECTIONS * join("function run_$place(argument::String)\ncount = ncodeunits(argument)\n$body\nend\n" for (place, body) in enumerate(bodies))

"The bodies that give another result than in stock Julia, for each kind of code."
find_wrong_loops(bodies) =
    [(bodies[place], is_direct, found) for is_direct in (false, true)
     for found in find_differences(make_loops(bodies), ["run_$place" => "abc" for place in eachindex(bodies)]; is_direct) for place in parse(Int, match(r"run_(\d+)", string(found)).captures[1])]

@testset "a loop over a value of the program" begin
    bodies = [
        # The elements.
        "all = \"\"\nfor item in Stack([count, 2, 3])\nall = string(all, item, \",\")\nend\nreturn all",
        "all = \"\"\nfor item in Stack(Int[])\nall = string(all, item, \",\")\nend\nreturn string(all, \"none\")",
        "all = \"\"\nfor (number, text) in Pairs(count + 2)\nall = string(all, number, text, \",\")\nend\nreturn all",
        "all = \"\"\nfor (_, text) in Pairs(count + 2)\nall = string(all, text, \",\")\nend\nreturn all",
        "all = \"\"\nfor pair in Pairs(count + 2)\nall = string(all, pair[1], pair[2], \",\")\nend\nreturn all",
        "all = 0\nfor item in Head(count, Head(2, End()))\nall = all * 10 + item\nend\nreturn string(all)",
        "all = 0\nfor item in End()\nall = all + 1\nend\nreturn string(all)",
        "all = 0\nfor node in Node(count, Node(2, nothing))\nall = all * 10 + node.value\nnode.value = 0\nend\nreturn string(all)",
        "all = \"\"\nfor item in Wrap{String}([argument, \"b\"])\nall = string(all, item)\nend\nfor item in Wrap{Int}([count, 2])\nall = string(all, item + 1)\nend\nreturn all",
        "all = \"\"\nfor item in TextView(\"aé€😀\\xe2\\x82\\xff\\xf0z\")\nall = string(all, item == 'a', string(item), \",\")\nend\nreturn all",
        "all = \"\"\nfor item in Mixed()\nif item isa Int\nall = string(all, item + count)\nelseif item isa String\nall = string(all, item)\nend\nend\nreturn all",
        "all = 0\nfor item in Named()\nall = all * 10 + item\nend\nreturn string(all)",
        # A value of an open type of the program selects its method in the run.
        "all = 0\nfor link in Link[Head(count, Head(2, End())), End()]\nfor item in link\nall = all * 10 + item\nend\nend\nreturn string(all)",
        "all = 0\nfor items in Union{Stack,Head}[Stack([count, 2]), Head(4, End())]\nfor item in items\nall = all * 10 + item\nend\nend\nreturn string(all)",
        "all = 0\nfor items in Any[Stack([count, 2]), 5, Head(4, End())]\nif items isa Union{Stack,Link}\nfor item in items\nall = all * 10 + item\nend\nend\nend\nreturn string(all)",
        # A state that is `nothing`.
        "all = 0\nfor item in Once(count)\nall = all * 10 + item\nend\nreturn string(all)",
        # A tuple whose count of parts only the run knows. A tuple with one part ends the loop before the body of its pass.
        "all = \"\"\nfor item in Rows(Tuple[(count, 2), (\"a\", 3, 4), (1.5, 4)])\nall = string(all, item isa Int, item isa String, \",\")\nend\nreturn all",
        "all = \"\"\ntry\nfor item in Rows(Tuple[(count, 2), (\"a\",)])\nall = string(all, item isa Int, item isa String, \",\")\nend\ncatch exception\nreturn string(all, exception isa BoundsError)\nend\nreturn all",
        "all = 0\ntry\nfor item in Rows(Tuple[(count,)])\nall = all + 1\nbreak\nend\ncatch exception\nreturn string(all, exception isa BoundsError)\nend\nreturn string(all)",
        "for item in Rows(Tuple[()])\nreturn \"a\"\nend\nreturn \"b\"",
        # The end of a pass and of the loop.
        "all = 0\nfor item in Endless()\nif item == 3\ncontinue\nend\nif item > count + 5\nbreak\nend\nall = all * 10 + item\nend\nreturn string(all)",
        "for item in Endless()\nif item > count + 5\nreturn string(item)\nend\nend\nreturn \"b\"",
        "all = 0\nfor item in Endless()\nall = all + item\nif item == 5000\nbreak\nend\nend\nreturn string(all)",
        "all = 0\nfor item in Endless()\ntry\nif item == 2\ncontinue\nelseif item == count + 3\nbreak\nend\nall = all * 10 + item\nfinally\nall = all + 1\nend\nend\nreturn string(all)",
        "all = \"\"\nfor a in Stack([1, 2, count])\nfor b in Stack([a, count])\nif b == 2\ncontinue\nend\nall = string(all, a, b, \",\")\nend\nfor (c, d) in Pairs(a)\nall = string(all, d, \";\")\nend\nend\nreturn all",
        # An exception of `iterate`, and a state that no method takes.
        "all = 0\nfor item in Lost()\nall = all + item\nend\nreturn string(all)",
        "all = 0\nfor item in Failing(count)\nall = all + 1\nend\nreturn string(all)",
        "all = 0\ntry\nfor item in Failing(count)\nall = all * 10 + item + 1\nend\ncatch exception\nreturn string(all, exception isa ErrorException)\nend\nreturn string(all)",
        "all = 0\ntry\nfor item in Failing(count - 3)\nall = all * 10 + item + 1\nend\ncatch exception\nreturn string(all, exception isa ErrorException)\nend\nreturn string(all)",
        "all = count\nfor item in Never()\nall = all + 1\nend\nreturn string(all)"]
    @test find_wrong_loops(bodies) == []
end

@testset "the variables of a loop that calls `iterate`" begin
    bodies = [
        # Each pass has a new variable, also for a closure that shares it.
        "adds = Function[]\nfor item in Stack([1, 2, count])\npush!(adds, x -> x + item)\nend\nreturn string(adds[1](1)::Int, adds[2](1)::Int, adds[3](1)::Int)",
        "adds = Function[]\nfor item in Stack([1, 2, count])\npush!(adds, x -> x + item)\nitem = item * 2\nend\nreturn string(adds[1](1)::Int, adds[2](1)::Int, adds[3](1)::Int)",
        "walk = function (last::Int)\nall = 0\nfor (item, _) in Pairs(last)\nall = all + item\nend\nreturn all\nend\nreturn string(walk(count), walk(10))",
        "item = \"x\"\nfor item in Stack([1, count])\nitem = item + 1\nend\nreturn item",
        # The body gives a variable another type than before the loop.
        "found = nothing\nfor item in Stack([1, count])\nfound = item\nend\nreturn string(found === nothing)",
        # The loop keeps its value when the body gives the variable another one, and `iterate` sees a change of the value.
        "stack = Stack([count, 2])\nall = 0\nfor item in stack\nstack = Stack([7, 8, 9])\nall = all * 10 + item\nend\nreturn string(all, length(stack.values))",
        "stack = Stack([count])\nall = 0\nfor item in stack\nif item < 6\npush!(stack.values, item + 1)\nend\nall = all * 10 + item\nend\nreturn string(all)"]
    @test find_wrong_loops(bodies) == []
end

@testset "a call of `iterate`" begin
    bodies = [
        "next = iterate(Stack([count, 5]))\nif next === nothing\nreturn \"b\"\nend\nreturn string(next[1], next[2], iterate(Stack([count]), next[2]) === nothing)",
        "values = [count, 5]\nfirst = iterate(values)\nif first === nothing\nreturn \"b\"\nend\nsecond = iterate(values, first[2])\nif second === nothing\nreturn \"c\"\nend\n" *
        "return string(first[1], first[2], second[1], second[2], iterate(values, second[2]) === nothing, iterate(values, 0) === nothing, iterate(Int[]) === nothing)",
        "all = \"\"\ntext = \"aé€😀\\xe2\\x82\\xff\\xf0\\xc0z\"\nnext = iterate(text)\nwhile next !== nothing\ncharacter, state = next\nall = string(all, state, character)\nnext = iterate(text, state)\nend\n" *
        "return string(all, iterate(\"\") === nothing, iterate(argument, 0) === nothing, iterate(argument, 9) === nothing)",
        "pair = (count, 5)\nfirst = iterate(pair)\nif first === nothing\nreturn \"b\"\nend\nnamed = iterate((width = count, height = 2), 2)\nif named === nothing\nreturn \"c\"\nend\n" *
        "return string(first[1], first[2], named[1], named[2], iterate(pair, 3) === nothing, iterate(()) === nothing)",
        "part = iterate((1, argument), 2)\nif part === nothing\nreturn \"b\"\nend\nvalue = part[1]\nreturn string(value isa String, part[2])",
        "rows = Tuple[(count, \"a\"), ()]\nall = \"\"\nfor row in rows\nnext = iterate(row)\nwhile next !== nothing\nvalue, state = next\nall = string(all, value isa Int, value isa String, state, \",\")\nnext = iterate(row, state)\nend\nend\nreturn all",
        "states = Any[2, 3]\nreturn string(iterate([1], states[1]) === nothing, iterate((1, 2), states[2]) === nothing, iterate(\"a\", states[1]) === nothing)"]
    @test find_wrong_loops(bodies) == []
end

@testset "the errors about `iterate`" begin
    structs = """
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        abstract type Size <: Number end
        struct Small <: Size end
        """
    find_messages(text) = last.(find_errors(ask_about(structs * text)))
    first_method(result) = "function Base.iterate(items::Box)\n    return $result\nend\n"
    next_method(result, type = "Int") = "function Base.iterate(items::Box, state::$type)\n    return $result\nend\n"
    loop(value, body = "count = count + 1"; arguments = "items::Box") = "function run($arguments)\n    count = 0\n    for item in $value\n        $body\n    end\n    return count\nend\n"
    missing_first(type) = ["there is no method iterate($type); `for` calls it for the first element, so write `Base.iterate`"]
    missing_next(type) = ["there is no method iterate(Box, $type); `for` calls it after each pass with the state of the pass, so write `Base.iterate`"]
    wrong_result(type) = ["`for` needs `nothing` or a tuple with the element and the state from `iterate`, which gives $type"]
    @test find_messages(loop("items")) == missing_first("Box")
    @test find_messages(loop("items"; arguments = "items::Shape")) == missing_first("Shape")
    @test find_messages(loop("Small()")) == missing_first("Small")
    @test find_messages(first_method("(1, 2)") * loop("items")) == missing_next("Int")
    @test find_messages(first_method("(1, \"a\")") * next_method("nothing") * loop("items")) == missing_next("String")
    for (result, type) in ("1" => "Int", "(1,)" => "Tuple{Int}", "items" => "Box", "[1, 2]" => "Vector{Int}", "Union{Int,Nothing}[1][1]" => "Union{Nothing,Int}")
        @test find_messages(first_method(result) * next_method("nothing") * loop("items")) == wrong_result(type)
        @test find_messages(first_method("(1, 2)") * next_method(result) * loop("items")) == wrong_result(type)
    end
    @test find_messages(first_method("(\"a\", 2)") * next_method("nothing") * loop("items", "count = count + item")) == ["`+` needs two numbers, it gets Int and String"]
    # Julia has methods for each number, so a type below `Number` must be exact.
    exact(type) = ["`for` needs a value of an exact type, items gives $type; test it with `isa` first"]
    for arguments in ("items", "items::Union{Box,Nothing}", "items::Union{Box,Vector{Int}}")
        @test find_messages(first_method("nothing") * loop("items"; arguments)) == []
        # The state after a pass goes to the second method, which a call with an open value needs too.
        @test find_messages(first_method("(1, 2)") * loop("items"; arguments)) == (arguments == "items::Union{Box,Nothing}" ? [replace(only(missing_next("Int")), "(Box" => "(Union{Nothing,Box}")] : [])
    end
    @test find_messages(first_method("nothing") * loop("items"; arguments = "items::Size")) == exact("Size")
    @test find_messages(loop("items"; arguments = "items::Union{Box,Nothing}")) == exact("Union{Nothing,Box}")
    @test find_messages(loop("5")) == ["`for` needs an array or a text, the value gives Int"]

    find_call_messages(value) = find_messages("function run(items::Box, value)\n    return $value\nend\n")
    @test find_call_messages("iterate(items)") == ["there is no method iterate(Box); write `Base.iterate`"]
    @test find_call_messages("iterate(value)") == find_call_messages("iterate(value, value)") == []
    @test find_call_messages("iterate(5)") == ["`iterate` needs an array, a text or a tuple, or a method of the program, the value gives Int"]
    @test find_call_messages("iterate([1], \"a\")") == ["the state of `iterate` needs Int, the value gives String"]
    @test find_call_messages("iterate([1], 1, 2)") == ["`iterate` needs 1 or 2 values, as in `iterate(items)` and `iterate(items, state)`"]
    @test find_call_messages("map(iterate, [[1]])") == ["iterate is a function of the language, which is no value; write a closure that calls it, such as `value -> iterate(value)`"]
    @test_throws "a method of it for a struct has the name `Base.iterate`" ask_about(structs * "function iterate(items::Box)\n    return nothing\nend\n")
    @test_throws "the method of `Base.iterate` needs an argument that takes only structs and abstract types of the program" ask_about("function Base.iterate(items::Vector{Int})\n    return nothing\nend\n")
end

# The code for each type of a method with type parameters has a stop in the place of an error.
@testset "a loop in a method with type parameters" begin
    text = COLLECTIONS * """
        struct Plain
            size::Int
        end
        struct Half end
        function Base.iterate(items::Half)
            return (1, 2)
        end
        function count_all(items::T) where {T}
            count = 0
            for item in items
                count = count + 1
            end
            return count
        end
        function add_sizes(items::T) where {T}
            count = 0
            for item in Stack([length(items), 2])
                count = count + item
            end
            return count
        end
        function run(argument::String)
            return string(count_all(Stack([1, 2])), count_all([1, 2, 3]), count_all(argument), count_all((1, 2)), count_all(Head(1, End())), add_sizes([1]))
        end
        function run_plain(argument::String)
            return string(count_all(Plain(1)))
        end
        function run_half(argument::String)
            return string(count_all(Half()))
        end
        function run_size(argument::String)
            return string(add_sizes(Plain(1)))
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "abcd"]; is_direct) == []
        results = run_calls(compile_program(text; is_direct), ["run_plain" => "", "run_half" => "", "run_size" => ""])
        @test getproperty.(results, :text) == ["there is no method iterate(Plain); `for` calls it for the first element, so write `Base.iterate`",
                                               "there is no method iterate(Half, Int); `for` calls it after each pass with the state of the pass, so write `Base.iterate`", "length needs an array or a text, items gives Plain"]
        @test results[1].exception == results[3].exception == "MethodError"
    end
end

@testset "a loop that calls `iterate` makes its values in each pass" begin
    text = COLLECTIONS * """
        mutable struct Cell
            value::Int
        end
        function make_cell(value::Int)
            return Cell(value)
        end
        function make_in_body(items::Stack)
            total = 0
            for item in items
                total = total + Cell(item).value
            end
            return total
        end
        function make_in_call(items::Stack)
            total = 0
            for item in items
                total = total + make_cell(item).value
            end
            return total
        end
        """
    # No number of bytes holds for each count of passes.
    @test read_made_bytes(ask_about(text), ["make_cell(Int)", "make_in_body(Stack)", "make_in_call(Stack)"]) == [16, nothing, nothing]
end

@testset "the facts of a loop that calls `iterate`" begin
    text = COLLECTIONS * """
        struct Taken
            values::Vector{Int}
        end
        function Base.iterate(items::Taken, state::Int = 1)
            if length(items.values) == 0
                return nothing
            end
            return (pop!(items.values), 1)
        end
        """
    keep(type, words, body = "count = count + 1") =
        last.(find_errors(ask_about(text * "function check(items::$type)\n    keeps($words)\n    count = 0\n    for item in items\n        $body\n    end\n    return count\nend\n")))
    @test keep("Stack", "!writes, !outside_effect, same_result") == []
    @test keep("Endless", "!throws") == []
    @test startswith(only(keep("Rows", "!throws")), "`check(Rows)` keeps `!throws`, and ")
    # No rule says that `iterate` gives `nothing` at the end.
    @test keep("Stack", "ends") == ["`check(Stack)` keeps `ends`, and a `for` that calls `iterate` has no known last pass"]
    @test startswith(only(keep("Taken", "!writes")), "`check(Taken)` keeps `!writes`, and this call can change items: ")
    @test only(keep("Link", "exact_types")) == "`check(Link)` keeps `exact_types`, and the call iterate(Link) selects its method when the program runs"
    # An element is a part of the value, and an error in the body stands at its own line.
    declared = find_errors(ask_about(text * "function check(items::Node)\n    declares(!writes)\n    for item in items\n        item.value = 1\n    end\n    return 1\nend\n"))
    @test declared == [("check(Node)", 4, "this assignment changes items, and the method declares `!writes`")]
end

# The values below have a type that only the run knows, so the run selects the methods of `iterate`, which have a type parameter. `Wrap` and `Deep` give the loop to the value in them.
const HIDDEN_ITERATES = """
    abstract type Items end
    struct Wrap{T} <: Items
        values::Vector{T}
    end
    struct Count{T<:Integer} <: Items
        last::T
    end
    struct Twice{T} <: Items
        value::T
    end
    struct Deep{T}
        inner::T
    end
    function hide(value)::Any
        return value
    end
    function Base.iterate(items::Wrap{T}) where {T}
        return iterate(items.values)
    end
    function Base.iterate(items::Wrap{T}, state) where {T}
        return iterate(items.values, state)
    end
    function Base.iterate(items::Count{T}) where {T}
        return (1, 1)
    end
    function Base.iterate(items::Count{T}, state::Int) where {T}
        if state >= items.last
            return nothing
        end
        return (state + 1, state + 1)
    end
    function Base.iterate(items::Twice{T}, state::Int = 0) where {T}
        if state == 2
            return nothing
        end
        return (items.value, state + 1)
    end
    function Base.iterate(items::Deep{T}) where {T<:Items}
        return iterate(items.inner)
    end
    function Base.iterate(items::Deep{T}, state) where {T<:Items}
        return iterate(items.inner, state)
    end
    function show_each(value)
        if value isa Int
            return string("Int ", value)
        elseif value isa String
            return string("String ", value)
        elseif value isa Float64
            return string("Float64 ", value)
        elseif value === nothing
            return "nothing"
        end
        return "other"
    end
    function walk(items::Items)
        text = ""
        for item in items
            text = string(text, show_each(item), ";")
        end
        return text
    end
    function walk_general(items::A) where {A<:Items}
        text = ""
        for item in items
            text = string(text, show_each(item), ";")
        end
        return text
    end
    function walk_wrap(items::Wrap{T}) where {T}
        text = ""
        count = 0
        for item in items
            if item isa T
                count = count + 1
            end
            for other in items
                text = string(text, show_each(other), ",")
            end
        end
        return string(text, count)
    end
    function walk_deep(items::Deep{T}) where {T<:Items}
        text = ""
        for item in items
            text = string(text, show_each(item), ";")
        end
        return text
    end
    function collect_all(items::Wrap{T}) where {T}
        found = T[]
        for item in items
            push!(found, item)
        end
        return string(length(found), found isa Vector{Int}, show_each(found[1]))
    end
    function step_array(items::Vector, state)
        next = iterate(items, state)
        if next === nothing
            return "nothing"
        end
        return string(show_each(next[1]), next[2])
    end
    function step_whole(items::Vector{<:Integer})
        next = iterate(items)
        if next === nothing
            return "nothing"
        end
        return string(next[1], next[2])
    end
    function step_by_step(items::Items)
        next = iterate(items)
        text = ""
        while next !== nothing
            item, state = next
            text = string(text, show_each(item), ";")
            next = iterate(items, state)
        end
        return text
    end
    """
const HIDDEN_ITEMS = ["Wrap([1, 2, 3])", "Wrap([\"a\", \"b\"])", "Wrap([2.5])", "Wrap(Int[])", "Wrap(Any[1, \"a\", nothing])", "Wrap{Union{Nothing,Int}}(Union{Nothing,Int}[1, nothing])", "Count(3)", "Count(UInt8(2))",
                      "Twice(1)", "Twice(\"a\")", "Twice(nothing)", "Deep(Wrap([1, 2]))", "Deep(Wrap([\"a\"]))", "Deep(Count(2))", "Deep(Twice(2.5))", "Deep(1)", "5"]
const HIDDEN_WALKS = [["$name(hide($items))" for name in ("walk", "walk_general", "walk_wrap", "walk_deep", "collect_all", "step_by_step") for items in HIDDEN_ITEMS];
                      ["step_array(hide($items), hide($state))" for items in ("[1, 2]", "Any[1, \"a\"]", "String[]") for state in ("1", "2", "3", "0", "-1", "9223372036854775807")];
                      ["step_whole(hide($items))" for items in ("[1, 2]", "UInt8[7]", "Int[]", "[\"a\"]")]]

@testset "an own iterate with a type parameter wins for a value whose type only the run knows" begin
    @test find_call_differences(HIDDEN_ITERATES, HIDDEN_WALKS) == []
end

# A value whose type only the run knows can be one of the program or one of the language.
const OPEN_ITERATES = COLLECTIONS * """
    struct Money <: Number
        size::Int
    end
    struct Plain
        size::Int
    end
    function name_item(item)
        if item isa Node
            return string("Node ", item.value)
        elseif item isa Tuple
            return string("Tuple ", item)
        end
        return string(typeof(item), " ", item)
    end
    function walk(items)
        text = ""
        count = 0
        for item in items
            count = count + 1
            count == 3 && continue
            count > 6 && break
            text = string(text, name_item(item), ";")
        end
        return text
    end
    function walk_parts(items)
        text = ""
        for (first, second) in items
            text = string(text, first, second, ";")
        end
        return text
    end
    function walk_twice(items)
        text = ""
        for item in items
            for other in items
                text = string(text, item == other)
                ncodeunits(text) > 200 && return text
            end
        end
        return text
    end
    function walk_vector(items::Union{Stack,Vector{Int},Nothing})::Int
        total = 0
        for item in items
            total = total + item
        end
        return total
    end
    function step(items)
        text = ""
        next = iterate(items)
        while next !== nothing && ncodeunits(text) < 100
            item, state = next
            text = string(text, name_item(item), ";")
            next = iterate(items, state)
        end
        return text
    end
    function name_step(items, state)
        next = iterate(items, state)
        if next === nothing
            return "nothing"
        end
        return string(name_item(next[1]), typeof(next[2]), next[2])
    end
    # The names of the fields are symbols, also beside an `iterate` that can take an unknown value.
    function walk_names(value)
        text = ""
        for name in fieldnames(typeof(value))
            text = string(text, name, isdefined(value, name), hasfield(typeof(value), name), ";")
        end
        return text
    end
    @noinline function hide(value)
        return value
    end
    """
const OPEN_VALUES = ["Stack([1, 2, 3])", "Stack(Int[])", "Pairs(3)", "Head(1, Head(2, End()))", "Node(1, Node(2, nothing))", "Wrap([\"a\", \"b\"])", "Wrap(Any[1, nothing])", "TextView(\"añ€𝔸b\")", "Endless()", "Failing(0)",
                     "Failing(2)", "Never()", "Mixed()", "Lost()", "Named()", "Once(3)", "Rows(Tuple[(1, 2), (3, 4)])", "Rows(Tuple[(1,), (3, 4)])", "[1, 2, 3, 4]", "Any[1, \"a\", nothing]", "Int[]", "[(1, 2), (3, 4)]",
                     "Vector{String}(undef, 2)", "(1, \"a\")", "()", "(a = 1, b = 'c')", "\"añ€𝔸b\"", "\"\"", "5", "2.5", "true", "'c'", "Money(3)", "Plain(1)", "nothing", ":ab", "name_step"]
const OPEN_STATES = ["1", "2", "3", "0", "-1", "9223372036854775807", "nothing", "true", "false", "\"a\"", "Int32(1)", "End()"]

@testset "a loop and a call of `iterate` with a value whose type only the run knows" begin
    # Two nodes are never the same in two runs.
    calls = ["$name(hide($value))" for name in ("walk", "walk_parts", "walk_twice", "step") for value in OPEN_VALUES if !(name == "walk_twice" && startswith(value, "Node"))]
    append!(calls, ["string(walk_vector($value))" for value in ("Stack([1, 2])", "[4, 5]", "nothing", "Stack(Int[])")])
    append!(calls, ["walk_names(hide($value))" for value in ("Head(1, End())", "Money(3)", "Plain(1)", "End()")])
    @test find_call_differences(OPEN_ITERATES, calls) == []
    # The run searches the memory at each new value, and the loop keeps its values through each search.
    @test withenv(() -> find_call_differences(OPEN_ITERATES, filter(contains(r"^(walk|step)"), calls)), "GIULIA_SEARCH_EACH" => "1") == []
    # An array and a text of an exact type throw a `TypeError` for a state that is no `Int`, and a text throws one for a state in a character. Julia calculates with such a state.
    calls = ["name_step(hide($value), hide($state))" for value in OPEN_VALUES for state in OPEN_STATES if !contains(value, r"^(Wrap|TextView)") || contains(state, r"^(1|2|0|-1|\d{9,})$")]
    # A state of another type than the language gives ends the run, and no `catch` takes this end.
    differences = filter(((call, text),) -> !contains(text, r"^Giulia has no `iterate` of `.*` and `.*` yet, and Julia has one$"), find_call_differences(OPEN_ITERATES, calls))
    @test differences == []
end

# `a, b = items`, `for (a, b) in values` and `f(items...)` take the elements of a value whose type only the run knows, also from an own `iterate`.
const TAKE_FORMS = OPEN_ITERATES * """
    mutable struct Pen
        first::Any
        second::Any
    end
    function name_all(values...)
        text = string(length(values))
        for value in values
            text = string(text, ";", name_item(value))
        end
        return text
    end
    function take_two(items)
        first, second = items
        return name_all(first, second)
    end
    function take_three(items)
        first, _, third = items
        return name_all(first, third)
    end
    function take_places(items)
        pen = Pen(0, 0)
        list = Any[0, 0]
        pen.first, pen.second = items
        list[2], list[1] = items
        return name_all(pen.first, pen.second, list[1], list[2])
    end
    function take_typed(items)
        first, second = items
        return string(first + second)
    end
    function take_again(items)
        first, second = 0, 0
        for round in 1:3
            first, second = items
        end
        return name_all(first, second)
    end
    function take_in_loop(items)
        text = ""
        for (first, second) in Any[items, (1, 2), items]
            text = string(text, name_all(first, second))
        end
        return text
    end
    function take_known(items::Union{Stack,Vector{Int},Nothing})
        first, second = items
        return first + second
    end
    function take_in_closure(items)
        action = ((first, second),) -> name_all(first, second)
        return action(items)
    end
    function pass_all(items)
        return name_all(items...)
    end
    function pass_more(items)
        return name_all(0, items..., "a", items...)
    end
    function make_list(items)
        return name_all((items..., 1), Any[items...], Any[1, items..., 2])
    end
    function catch_missing(items)
        try
            first, second, third, fourth, fifth = items
        catch exception
            return string(exception isa BoundsError, " ", typeof(exception))
        end
        return "all"
    end
    """
const TAKE_NAMES = ["take_two", "take_three", "take_places", "take_typed", "take_again", "take_in_loop", "take_in_closure", "catch_missing", "pass_all", "pass_more", "make_list"]

@testset "the facts of `a, b = items` and `f(items...)` with an own `iterate`" begin
    types = "struct Taken\n    values::Vector{Int}\nend\n"
    pop_first = "function Base.iterate(items::Taken, state::Int = 1)\n    if length(items.values) == 0\n        return nothing\n    end\n    return (pop!(items.values), 1)\nend\n"
    for body in ("first, second = items\n    return 1", "for (first, second) in Any[items]\n    end\n    return 0", "return length((items..., 1))"), type in ("Any", "Union{Taken,Vector{Any}}")
        keep(words, methods) = find_errors(ask_about(types * methods * "function check(items::$type)\n    keeps($words)\n    $body\nend\n"))
        @test keep("ends, !writes", "") == []
        # The own `iterate` changes its value, and no rule says that it gives `nothing` at the end. The message names no function that the program does not have.
        for (word, reason) in ("ends" => "the compiler can not say that this call ends", "!writes" => "the compiler can not say what this call changes")
            # The own `iterate` can also change the array of the loop.
            word == "ends" && startswith(body, "for") && (@test contains(last(only(keep(word, pop_first))), "can change the array of the loop"); continue)
            @test keep(word, pop_first) == [("check($type)", 3, "`check($type)` keeps `$word`, and $reason: it takes the elements with `iterate`, which selects its method when the program runs; test each value of an open type with `isa` first, or write its type behind it")]
        end
    end
    keep(word) = last(only(find_errors(ask_about(types * pop_first * "function check(items)\n    keeps($word)\n    return length((items..., 1))\nend\n"))))
    @test keep("!makes") == "`check(Any)` keeps `!makes`, and this call can make a value: it makes an array for the elements"
    @test find_missing_facts(TAKE_FORMS, ["$name(hide(1))" for name in TAKE_NAMES]) == []
end

@testset "`a, b = value` takes the elements of a value whose type the compiler knows as one of the program" begin
    values = filter(contains(r"^(Stack|Pairs|Head|Wrap|TextView|Endless|Failing|Never|Mixed|Lost|Named|Once|Rows)\("), OPEN_VALUES)
    # The value stands in the text, in a variable with this type, and in a loop, which checks its body more than one time.
    bodies = [replace(form, "VALUE" => value) for value in values for form in ("first, second = VALUE\n    return name_all(first, second)", "first, _, third = VALUE\n    return name_all(first, third)",
                  "value = VALUE\n    list = Any[0, 0]\n    for index in 1:2\n        list[2], list[1] = value\n    end\n    return name_all(list[1], list[2])")]
    runs = join("function run_$place(text::String)\n    $body\nend\n" for (place, body) in enumerate(bodies))
    @test [(bodies[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in find_differences(TAKE_FORMS * runs, ["run_$place" => "a" for place in eachindex(bodies)])] == []
end

@testset "a value whose type only the run knows gives its elements to `a, b = items` and to `f(items...)`" begin
    # Each function stands there a second time as a general code.
    general = join("function general_$(match[1])(items::T) where {T}\n$(match[2])\nend\n" for match in eachmatch(r"^function (\w+)\(items\)\n(.*?)\nend$"ms, TAKE_FORMS) if match[1] in TAKE_NAMES)
    # A list from `Endless` has no end, and stock Julia itself stops with a wrong instruction at `f(items...)` when `iterate` gives a tuple with names.
    is_whole(name) = startswith(name, r"pass|make")
    calls = ["$start$name(hide($value))" for start in ("", "general_") for name in TAKE_NAMES for value in OPEN_VALUES if !(is_whole(name) && value in ("Endless()", "Named()"))]
    append!(calls, ["string(take_known($value))" for value in ("Stack([1, 2, 3])", "[4, 5]", "Stack([1])", "nothing")])
    @test count("function general_", general) == length(TAKE_NAMES)
    @test find_call_differences(TAKE_FORMS * general, calls) == []
    # The run searches the memory at each new value, and the elements that wait for their place stay there.
    @test withenv(() -> find_call_differences(TAKE_FORMS * general, calls), "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1") == []    # An exception that nothing catches has the text of Julia.
    values = ["Stack([1])", "Stack(Int[])", "Head(1, End())", "Failing(0)", "Failing(1)", "Mixed()", "Lost()", "Rows(Tuple[(1,)])", "Plain(1)", "[1]", "nothing", "name_step"]
    bodies = ["$name(hide($value))" for name in ("take_two", "take_three", "take_in_loop", "general_take_two", "pass_all") for value in values]
    runs = join("function run_$place(text::String)\n    return $body\nend\n" for (place, body) in enumerate(bodies))
    @test [(bodies[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in find_differences(TAKE_FORMS * general * runs, ["run_$place" => "a" for place in eachindex(bodies)])] == []
end
