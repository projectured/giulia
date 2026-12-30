# A look at the repair of fault 102 on the branch `wrong-answers`, 5bc8e8ed0, before its land: a list whose elements are a union with a tuple, such as `Vector{Union{Nothing,Tuple{Item,Int}}}`. The struct in the tuple
# goes away, comes back with another kind of field, gets type parameters, or refers to itself. After each edit, the errors and the tests must be those of a new server with the same text. The values must also be right
# when the run process searches for free memory at each new value, because the change decides which elements hold an address.
#
#   julia --project test/runtests.jl test/adversarial/ListOfUnionWithTuple.jl

load_helpers("NewServerUse", "InstanceUse")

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
