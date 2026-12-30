# Random edits of methods and of structs. The state after each edit is the one of the server in Julia, or of a new server.
#
# Each part starts servers of its own, because it compares two servers.

using Random

load_helpers("InstanceUse", "NamedProgram", "NewServerUse", "ServerUse")

# CallersOfBothServers
#
# Random edits add, change and remove methods with default values, keywords and rest arguments, beside calls with a list. After each edit, the server in Julia and
# the server in Giulia give the same answer, also the same callers of each changed method (fault 154).

const CALLER_METHODS = [
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...; size = 1)\n    return size + length(others)\nend",
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...)\n    return length(others)\nend",
    "draw(String)" => "function draw(text::String = \"a\")\n    return 0\nend",
    "draw(String)" => "function draw(text::String = \"a\"; size = 2)\n    return size\nend",
    "draw(Vararg{String})" => "function draw(texts::String...)\n    return length(texts)\nend",
    "draw(Any, Any)" => "function draw(x, y = 3; size = 4)\n    return size\nend",
    "draw(Any, Any)" => "function draw(x, y = 3)\n    return other\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...; size = 2)\n    return Crate(size, length(items))\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...)\n    return Crate(0, length(items))\nend",
    "Crate{String}(Int)" => "function Crate{String}(count::Int = 3)\n    return Crate(\"a\", count)\nend"]

const CALLER_USES = """
    struct Crate{T}
        value::T
        count::Int
    end

    function draw(x::Symbol)
        return 9
    end

    function draw_list(items)
        return draw(items...; size = 7)
    end

    function draw_plain(items)
        return draw(items...)
    end

    function draw_open(items, size)
        return draw(items...; size = size)
    end

    function draw_none()
        return draw()
    end

    function make_list(items)
        return Crate{Int}(items...)
    end

    function make_key(items)
        return Crate{Int}(items...; size = 5)
    end

    function make_text(items)
        return Crate{String}(items...)
    end

    function test_list()
        return draw_list([1, 2]) == 8
    end

    function test_plain()
        return draw_plain((1, 2)) == 1
    end

    function test_make()
        return make_list([1, 2, 3]).count == 3
    end
    """

@testset "both servers name the same callers, seed $seed" for seed in 1:4
    random = MersenneTwister(seed)
    with_both_servers() do ask
        ask("set", "--all"; input = CALLER_USES)
        present = Set{String}()
        for step in 1:14
            (slot, text) = rand(random, CALLER_METHODS)
            if slot in present && rand(random, Bool)
                ask("delete", slot, "--all")
                delete!(present, slot)
            else
                ask("set", "--all"; input = text)
                push!(present, slot)
            end
        end
    end
end

# CallersOfMoreForms
#
# As CallersOfBothServers.jl, with callers that change, functions that call each other, default values that call a function, methods with a type parameter, inner
# functions, structs with the constructors that the compiler makes, new names of functions, and the question `uses`. Both servers give the same answer.

const MORE_METHODS = [
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...; size = 1)\n    return size + length(others)\nend",
    "draw(Int, Vararg{Any})" => "function draw(x::Int, others...)\n    return length(others)\nend",
    "draw(String)" => "function draw(text::String = \"a\")\n    return 0\nend",
    "draw(String)" => "function draw(text::String = \"a\"; size = count_it(2))\n    return size\nend",
    "draw(Any, Any)" => "function draw(x, y = 3; size = 4)\n    return size\nend",
    "draw(Any, Any)" => "function draw(x, y = count_it(x))\n    return y\nend",
    "draw(Vector{T}) where {T}" => "function draw(items::Vector{T}, size::Int = 5) where {T}\n    return size + length(items)\nend",
    "count_it(Any)" => "function count_it(x)\n    return 1\nend",
    "count_it(Any)" => "function count_it(x, y = 2; size = 0)\n    return y + size\nend",
    "count_it(Int)" => "function count_it(x::Int = 4)\n    return paint(x)\nend",
    "paint(Any)" => "function paint(x; size = 3)\n    return size\nend",
    "paint(Any)" => "function paint(x)\n    return draw(x, x)\nend",
    "paint(Int)" => "function paint(x::Int = 2, others...)\n    return x\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...; size = 2)\n    return Crate(size, length(items))\nend",
    "Crate{Int}(Vararg{Any})" => "function Crate{Int}(items...)\n    return Crate(0, length(items))\nend",
    "Crate{String}(Int)" => "function Crate{String}(count::Int = 3)\n    return Crate(\"a\", count)\nend",
    "Crate(Symbol)" => "function Crate(name::Symbol, count::Int = count_it(1))\n    return Crate(name, count, 1)\nend",
    "draw_list(Any)" => "function draw_list(items)\n    return draw(items...; size = 7)\nend",
    "draw_list(Any)" => "function draw_list(items, size = 7)\n    return draw(items...)\nend",
    "draw_list(Any)" => "function draw_list(items; size = 7)\n    return draw(items..., 1; size = size)\nend",
    "draw_all(Any)" => "function draw_all(items)\n    return map(x -> draw(x), items)\nend",
    "draw_all(Any)" => "function draw_all(items)\n    action = (x, y = 1) -> count_it(x, y)\n    return action(items) + action(items, 2)\nend",
    "make(Any)" => "function make(items)\n    return (Crate{Int}(items...), Crate{String}(items...), paint())\nend",
    "make(Any)" => "function make(items)\n    return Crate{Int}(items...; size = count_it())\nend"]

const MORE_USES = """
    struct Crate{T}
        value::T
        count::Int
    end

    function draw(x::Symbol)
        return 9
    end

    function count_it(x::Symbol)
        return 8
    end

    function paint(x::Symbol)
        return 7
    end

    function draw_list(items::Symbol)
        return draw(items)
    end

    function draw_open(items, size)
        return draw(items...; size = size)
    end

    function draw_none()
        return draw() + count_it() + paint()
    end

    function make_key(items)
        return Crate{Int}(items...; size = 5)
    end

    function test_list()
        return draw_open([1, 2], 7) == 8
    end

    function test_symbols()
        return draw(:a) + count_it(:a) + paint(:a) + draw_list(:a) == 33
    end
    """

@testset "both servers give the same answers, seed $seed" for seed in 1:14
    random = MersenneTwister(seed)
    with_both_servers() do ask
        ask("set", "--all"; input = MORE_USES)
        present = Set{String}()
        names = Dict("draw" => "draw", "count_it" => "count_it", "paint" => "paint")
        rename_words(text) = reduce((t, name) -> replace(t, Regex("\\b$name\\b") => names[name]), collect(keys(names)); init = text)
        for step in 1:16
            (slot, text) = rand(random, MORE_METHODS)
            kind = rand(random, 1:12)
            if kind <= 4 && !isempty(present)
                slot = rand(random, sort!(collect(present)))
                ask("delete", rename_words(slot), "--all")
                delete!(present, slot)
            elseif kind == 5
                name = rand(random, sort!(collect(keys(names))))
                new_name = names[name] == name ? "$(name)_new" : name
                ask("rename", names[name], new_name, "--all")
                names[name] = new_name
            elseif kind == 6
                ask("uses", names[rand(random, sort!(collect(keys(names))))])
            else
                ask("set", "--all"; input = rename_words(text))
                push!(present, slot)
            end
            haskey(ENV, "STEPS_FOLDER") && open(io -> println(io, "step $step kind $kind: ", kind == 5 ? names : slot, "\n", kind > 6 ? rename_words(text) : ""), joinpath(ENV["STEPS_FOLDER"], "$seed.txt"), "a")
        end
    end
end

# ListOfUnionWithTuple
#
# A list has elements of a union with a tuple, such as `Vector{Union{Nothing,Tuple{Item,Int}}}`. The struct in the tuple goes away, comes back with another kind of
# field, gets type parameters, or refers to itself. After each edit, the errors and the tests are those of a new server with the same text (fault 102). The values
# are also right when the run process searches for free memory at each new value, because the type decides which elements hold an address.

# The first line of the text of a whole program.
const GROUP_LINE = "# group main.gl\n\n"

# The type of an element, and a value of it, where `I` is an item.
const TUPLE_ELEMENTS = ["Union{Nothing,Tuple{Item,Int}}" => "(I, 2)", "Union{Nothing,@NamedTuple{a::Item,b::Int}}" => "(a = I, b = 2)", "Union{Nothing,Tuple{Tuple{Item,Int},String}}" => "((I, 2), string(3))",
                        "Union{Int,Tuple{Item,Int}}" => "(I, 2)", "Union{String,Tuple{Item,Int}}" => "(I, 2)", "Union{Nothing,Tuple{Item,Int},Tuple{Int,Item}}" => "(2, I)", "Union{Nothing,Tuple{Vector{Item},Int}}" => "(Item[I], 2)",
                        "Union{Nothing,Box{Item}}" => "Box{Item}(I)", "Union{Nothing,Tuple{Box{Item},Int}}" => "(Box{Item}(I), 2)", "Tuple{Union{Nothing,Item},Int}" => "(I, 2)", "Union{Nothing,Tuple{Union{Nothing,Item},Int}}" => "(I, 2)",
                        "Union{Nothing,Tuple{Any,Item}}" => "(string(2), I)", "Union{Nothing,Tuple{Shape,Int}}" => "(I, 2)", "Union{Nothing,Tuple{Loop,Item}}" => "(Loop(nothing, 1), I)", "Union{Nothing,Tuple{Item,Item}}" => "(I, I)",
                        "Union{Nothing,Tuple{Pack,Int}}" => "(Pack((I, 2)), 2)", "Union{Nothing,Pack}" => "Pack((I, 2))", "Union{Nothing,Tuple{Vector{Union{Nothing,Tuple{Item,Int}}},Int}}" => "(Union{Nothing,Tuple{Item,Int}}[(I, 3), nothing], 2)"]

const TUPLE_START = """
    abstract type Shape end
    struct Box{T}
        value::T
    end
    mutable struct Loop
        next::Union{Nothing,Tuple{Loop,Item}}
        size::Int
    end
    struct Pack
        part::Tuple{Item,Int}
    end
    """

# The struct, and the function that makes an item with a number and gives the number back.
const ITEMS = [
    "a number" => "struct Item <: Shape\n    size::Int\nend\nfunction make_item(size::Int)\n    return Item(size)\nend\nfunction read_item(item::Item)::Int\n    return item.size\nend\n",
    "a text" => "struct Item <: Shape\n    size::String\nend\nfunction make_item(size::Int)\n    return Item(string(size))\nend\nfunction read_item(item::Item)::Int\n    return ncodeunits(item.size)\nend\n",
    "a type that is missing" => "struct Item <: Shape\n    size::MissingType\nend\n",
    "an item that changes" => "mutable struct Item <: Shape\n    size::Int\nend\nfunction make_item(size::Int)\n    return Item(size)\nend\nfunction read_item(item::Item)::Int\n    return item.size\nend\n",
    "a tuple with a type that is missing" => "struct Item <: Shape\n    size::Tuple{MissingType,Int}\nend\n",
    "an item with an item" => "struct Item <: Shape\n    items::Vector{Union{Nothing,Tuple{Item,Int}}}\nend\nfunction make_item(size::Int)\n    return Item([nothing, (Item(Union{Nothing,Tuple{Item,Int}}[]), size)])\nend\nfunction read_item(item::Item)::Int\n    return length(item.items)\nend\n",
    "type parameters" => "struct Item{A} <: Shape\n    size::A\nend\nfunction make_item(size::Int)\n    return Item{Int}(size)\nend\nfunction read_item(item::Item)::Int\n    return 1\nend\n",
    "no field" => "struct Item <: Shape\nend\nfunction make_item(size::Int)\n    return Item()\nend\nfunction read_item(item::Item)::Int\n    return 1\nend\n",
    "an abstract type" => "abstract type Item <: Shape end\nstruct Leaf <: Item\n    size::Int\nend\nfunction make_item(size::Int)\n    return Leaf(size)\nend\nfunction read_item(item::Item)::Int\n    return 2\nend\n",
    "a number and a text" => "struct Item <: Shape\n    count::Int\n    size::Union{Int,String}\nend\nfunction make_item(size::Int)\n    return Item(size, string(size))\nend\nfunction read_item(item::Item)::Int\n    return item.count\nend\n"]

"Functions that keep many values of each element type in a list, a field and a grid, and a sum of what is in them."
function make_list_program()
    texts = String[TUPLE_START]
    for (index, (type, value)) in enumerate(TUPLE_ELEMENTS)
        none = startswith(type, "Union{Nothing") ? "nothing" : startswith(type, "Union{Int") ? "7" : startswith(type, "Union{String") ? "\"b\"" : ""
        filled = replace(value, r"\bI\b" => "make_item(index)")
        none = startswith(type, "Tuple") ? "(nothing, 5)" : none
        push!(texts, """
            struct Keep_$index
                items::Vector{$type}
                last::$type
            end
            function make_$index(count::Int)
                items = $type[]
                for index in 1:count
                    if rem(index, 3) == 0
                        push!(items, $none)
                    else
                        push!(items, $filled)
                    end
                end
                return Keep_$index(items, items[1])
            end
            function read_$index(count::Int)::String
                keep = make_$index(count)
                copied = copy(keep.items)
                copied[1] = $none
                other = make_$index(count)
                empties = 0
                for item in keep.items
                    if item === $(startswith(type, "Union{Nothing") ? "nothing" : "0")
                        empties = empties + 1
                    end
                end
                return string(empties, " ", length(string(keep.items[2])) > 0, " ", length(copied), " ", string(keep.last) == string(other.last), " ", string(keep.items) == string(other.items))
            end
            function test_$index()
                return read_$index(12) == "$(startswith(type, "Union{Nothing") ? 4 : 0) true 12 true true"
            end
            """)
    end
    return join(texts)
end

function read_state(answer)
    haskey(answer, "errors") || error("the server refused the text: $answer")
    tests = answer["tests"]
    return sort!([string(item["slot"], " line ", get(item, "line", 0), ": ", item["message"]) for item in answer["errors"]]), sort!([item["test"] => item["error_in"] for item in tests["blocked"]]),
           sort!([string(item["test"], ": ", item["outcome"], " ", get(item, "reason", get(item, "exception", ""))) for item in tests["problems"]]), string(get(tests, "error", ""), " passed ", tests["passed"], ", blocked ", answer["blocked_count"])
end

@testset "a list of a union with a tuple whose types change" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    wrong = String[]
    tell(text) = (println(report, text); flush(report); push!(wrong, text))
    program = make_list_program()
    fresh = [with_new_server(send -> read_state(ask_json(send, "set", "main", "--whole", "--all"; input = GROUP_LINE * item * program)), mktempdir(); search_each = "1") for (_, item) in ITEMS]
    for (index, (name, _)) in enumerate(ITEMS)
        println(report, "=== ", name, "\t", length(fresh[index][1]), " errors, ", length(fresh[index][2]), " blocked, ", fresh[index][3], " ", fresh[index][4])
        foreach(error -> println(report, "\t", error), first(fresh[index][1], 6))
    end
    with_new_server(mktempdir()) do send
        set(item) = read_state(ask_json(send, "set", "main", "--whole", "--all"; input = GROUP_LINE * item * program))
        # Each item after each other one would be 90 edits, so the order goes through the list two times, with steps of 1 and of 3.
        order = [1:length(ITEMS); [mod1(1 + 3 * step, length(ITEMS)) for step in 1:length(ITEMS)]]
        for (step, index) in enumerate(order)
            state = set(last(ITEMS[index]))
            for part in 1:4
                state[part] == fresh[index][part] || tell("step $step, $(first(ITEMS[index])) after $(step == 1 ? "nothing" : first(ITEMS[order[step - 1]])), part $part\t$(state[part] isa Vector ? (setdiff(state[part], fresh[index][part]), setdiff(fresh[index][part], state[part])) : (state[part], fresh[index][part]))")
            end
        end
        # The struct goes away, and another edit takes a caller.
        answer = ask_json(send, "delete", "main", "Item", "--all")
        println(report, "=== delete\t", first(string(answer), 600))
        contains(string(answer), "a fault in the server") && tell("delete: $answer")
    end
    for (index, state) in enumerate(fresh)
        contains(string(state), "a fault in the server") && tell("$(first(ITEMS[index])): a fault in the server")
        isempty(state[3]) || tell("$(first(ITEMS[index])): problems $(state[3])")
    end
    report === devnull || close(report)
    @test wrong == []
end
