# The source of a merge can have a new method of a function that both branches use already, such as an own `isless(Own, Own)`. The function `order(a, b)` of both branches calls `isless(a, b)` with
# values of any type, so no definition of the source names the new method. `giulia merge a b --only test_a --with-used` brings it with the test, and without `--with-used` the answer names it as
# missing. A method for a type that the test does not reach stays away (decision 334, fault 340). The same holds for a definition that a
# text of both branches names and that only the source has.

load_helpers("InstanceUse", "NewServerUse")

make_struct(name) = "struct $name\n    size::Int\nend\n\n"
make_order(name) = "function Base.isless(a::$name, b::$name)::Bool\n    return a.size > b.size\nend\n\n"
make_test(value) = "function test_a()::Bool\n    return $value\nend\n"
const OWN, OTHER = make_struct("Own"), make_struct("Other") * make_order("Other")
const ORDERED = OWN * make_order("Own")

# A form, the text that both branches have, what only the source has, the slot of the method that the test needs, and the definition that uses it. Each test gives `true` in stock Julia, which the
# first test set checks.
const REACHED_PROGRAMS = [
    ("a call with values of any type", "function order(a, b)\n    return isless(a, b)\nend\n", ORDERED * make_test("order(Own(3), Own(1))"), "isless(Own, Own)", "order(Any, Any)"),
    ("the struct is in both branches", OWN * "function order(a, b)\n    return isless(a, b)\nend\n", make_order("Own") * make_test("order(Own(3), Own(1))"), "isless(Own, Own)", "order(Any, Any)"),
    ("the default value of a keyword", "function order(a::T, b::T; lt = isless) where {T}\n    return lt(a, b)\nend\n", ORDERED * make_test("order(Own(3), Own(1))"), "isless(Own, Own)", ""),
    ("a closure", "function order(a, b)\n    lt = (x, y) -> isless(x, y)\n    return lt(a, b)\nend\n", ORDERED * make_test("order(Own(3), Own(1))"), "isless(Own, Own)", ""),
    ("a chain of two functions", "function order(a, b)\n    return isless(a, b)\nend\n\nfunction order_items(items::Vector{Any})\n    return order(items[1], items[2])\nend\n",
     ORDERED * make_test("order_items(Any[Own(3), Own(1)])"), "isless(Own, Own)", "order_items(Vector{Any})"),
    # The own method comes only through `order`, and then it needs definitions that only the source has.
    ("a method that needs a constant", "function order(a, b)\n    return isless(a, b)\nend\n",
     "const STEP = 1\n\n" * replace(ORDERED, "b.size" => "b.size + STEP") * make_test("order(Own(3), Own(1)) && !order(Own(2), Own(1))"), "isless(Own, Own)", "order(Any, Any)"),
    ("a method that needs a chain of three definitions", "function order(a, b)\n    return isless(a, b)\nend\n",
     replace(ORDERED, "b.size" => "shift(b)") *
     "const STEP = 1\n\nfunction get_step()::Int\n    return STEP\nend\n\nfunction shift(own::Own)::Int\n    return own.size + get_step()\nend\n\n" * make_test("order(Own(3), Own(1)) && !order(Own(2), Own(1))"), "isless(Own, Own)", "order(Any, Any)"),
    # Without the own method, `==` of the language compares the values, and the test gives another result without an error.
    ("an own `==`", OWN * "function same(a, b; test = ==)\n    return test(a, b)\nend\n", "function Base.:(==)(a::Own, b::Own)::Bool\n    return a.size == b.size + 1\nend\n\n" * make_test("same(Own(2), Own(1))"),
     "==(Own, Own)", ""),
    ("a method of a function of the program", "function weigh(value)::Int\n    return 0\nend\n\nfunction find_weight(a; by = weigh)::Int\n    return by(a)\nend\n",
     OWN * "function weigh(own::Own)::Int\n    return own.size\nend\n\nfunction weigh(other::Other)::Int\n    return 0\nend\n\n" * make_test("find_weight(Own(1)) == 1"), "weigh(Own)", ""),
    ("a method of the type above", "function order(a, b)\n    return isless(a, b)\nend\n",
     "abstract type Above end\n\nstruct Below <: Above\n    size::Int\nend\n\n" * replace(make_order("Above"), "a.size > b.size" => "true") * make_test("order(Below(3), Below(1))"), "isless(Above, Above)", "order(Any, Any)"),
    # The numbers of the types in the store give the order of the types in the slot, so this form names no slot.
    ("one type of a union is enough", "function weigh(value)::Int\n    return 0\nend\n\nfunction find_weight(a)::Int\n    return weigh(a)\nend\n",
     OWN * "struct Far\n    size::Int\nend\n\nfunction weigh(own::Union{Own,Far})::Int\n    return own.size\nend\n\n" * make_test("find_weight(Own(1)) == 1"), "", ""),
    ("only types of the language", "function weigh(value)::Int\n    return 0\nend\n\nfunction find_weight(a)::Int\n    return weigh(a)\nend\n",
     "function weigh(value::Int)::Int\n    return value\nend\n\n" * make_test("find_weight(1) == 1"), "weigh(Int)", ""),
    ("a type parameter with a limit", "function weigh(value)::Int\n    return 0\nend\n\nfunction find_weight(a)::Int\n    return weigh(a)\nend\n",
     OWN * "function weigh(items::Vector{T})::Int where {T<:Own}\n    return length(items)\nend\n\n" * make_test("find_weight([Own(1)]) == 1"), "", ""),
    ("the call of a value of a struct", OWN * "struct Same\n    count::Int\nend\n\nfunction use(action, a, b)\n    return action(a, b)\nend\n",
     "function (same::Same)(a::Own, b::Own)::Bool\n    return a.size == b.size + same.count\nend\n\n" * make_test("use(Same(1), Own(2), Own(1))"), "(::Same)(Own, Own)", ""),
    ("a `hasmethod` beside a call of another method", OWN * "function weigh(value::Int)::Int\n    return value\nend\n\nfunction has_weight()::Bool\n    return weigh(1) == 1 && hasmethod(weigh, Tuple{Own})\nend\n",
     "function weigh(own::Own)::Int\n    return own.size\nend\n\nfunction weigh(other::Other)::Int\n    return 0\nend\n\n" * make_test("has_weight()"), "weigh(Own)", "has_weight()"),
    ("an `applicable` with a value that only the run knows", OWN * "function weigh(value::Int)::Int\n    return value\nend\n\nfunction has_weight(value)::Bool\n    return applicable(weigh, value)\nend\n",
     "function weigh(own::Own)::Int\n    return own.size\nend\n\nfunction weigh(other::Other)::Int\n    return 0\nend\n\n" * make_test("has_weight(Own(1))"), "weigh(Own)", "has_weight(Any)"),
    ("a new constructor", OWN * "function build(::Type{T}, value) where {T}\n    return T(value)\nend\n", "function Own(text::String)\n    return Own(ncodeunits(text))\nend\n\n" * make_test("build(Own, \"ab\").size == 2"), "Own(String)", ""),
    ("a function that only the source has", "function find_weight(a; by = weigh)::Int\n    return by(a)\nend\n", OWN * "function weigh(own::Own)::Int\n    return own.size\nend\n\n" * make_test("find_weight(Own(1)) == 1"), "weigh(Own)", ""),
    ("a constant that only the source has", "function find_weight(a::Int)::Int\n    return a + WEIGHT\nend\n", "const WEIGHT = 2\n\n" * make_test("find_weight(1) == 3"), "WEIGHT", "find_weight(Int)")]

@testset "stock Julia: $title" for (title, shared, text, _, _) in REACHED_PROGRAMS
    space = Module()
    include_string(space, shared * "\n" * OTHER * text)
    @test Base.invokelatest(getglobal(space, :test_a))
end

@testset "a merge brings the methods that a test reaches in functions of both branches" begin
    mktempdir() do folder
        with_new_server(folder) do send
            passes(branch) = contains(last(send("test", branch, "--all")), "\"passed\": 1, \"problems\": [], \"blocked\": []")
            read_answer(answer) = first(read_json_value(answer))
            for (index, (title, shared, text, slot, user)) in enumerate(REACHED_PROGRAMS)
                source, target, named = "source-$index", "target-$index", "named-$index"
                @testset "$title" begin
                    send("branch", target, "main")
                    @test first(send("set", target; input = shared)) == 0
                    foreach(branch -> send("branch", branch, target), (source, named))
                    @test first(send("set", source; input = OTHER * text)) == 0
                    @test passes(source)
                    # Without the option, the answer names what stays away, also when no error says so.
                    code, answer = send("merge", source, named, "--only", "test_a", "--all")
                    found = Dict(entry["definition"] => entry["used_by"] for entry in read_answer(answer)["missing"])
                    @test isempty(slot) || haskey(found, slot)
                    @test isempty(user) || found[slot] == [user]
                    @test !any(contains("Other"), keys(found))
                    count = read_answer(answer)["with_used"]
                    code, answer = send("merge", source, target, "--only", "test_a", "--with-used", "--all")
                    found = read_answer(answer)
                    added = [change["slot"] for change in found["changes"] if change["change"] == "added"]
                    @test code == 0 && (isempty(slot) || slot in added) && !any(contains("Other"), added)
                    @test found["missing"] == [] && found["with_used"] == 0 && count == length(added) - 1
                    @test passes(target)
                    # The same merge into the branch that has the test already brings the rest.
                    @test first(send("merge", source, named, "--only", "test_a", "--with-used", "--all")) == 0 && passes(named)
                end
            end
        end
    end
end

@testset "a decision with another text needs only what this text uses" begin
    mktempdir() do folder
        with_new_server(folder) do send
            ask(arguments...; input = "") = first(read_json_value(last(send(arguments...; input))))
            find_missing(answer) = [entry["definition"] => entry["used_by"] for entry in answer["missing"]]
            ask("set", "main"; input = OWN * "function order(a, b)\n    return isless(a, b)\nend\n\n" * make_test("order(1, 2)"))
            foreach(branch -> ask("branch", branch, "main"), ("source", "target", "direct"))
            ask("set", "source"; input = make_order("Own") * make_test("order(Own(3), Own(1))"))
            ask("set", "direct"; input = make_order("Own") * make_test("isless(Own(3), Own(1))")), ask("set", "target"; input = make_test("order(1, 3)"))
            for (source, user) in (("source", "order(Any, Any)"), ("direct", "test_a()"))
                foreach(branch -> ask("branch", "$branch-$source", "target"), ("taken", "other", "removed"))
                merge(branch, words...; input = "") = ask("merge", source, "$branch-$source", words..., "--only", "test_a", "--all", "-"; input)
                @test haskey(ask("merge", source, "taken-$source", "--only", "test_a"), "conflicts")
                # The text of the source needs the own method, and the answer names it. A text without the call needs nothing.
                text = source == "source" ? "order(Own(3), Own(1))" : "isless(Own(3), Own(1))"
                @test (answer = merge("taken"; input = make_test(text)); find_missing(answer) == ["isless(Own, Own)" => [user]] && answer["with_used"] == 1)
                @test (answer = merge("other"; input = make_test("true")); isempty(find_missing(answer)) && answer["with_used"] == 0)
                @test (answer = merge("removed", "test_a"); isempty(find_missing(answer)) && answer["with_used"] == 0)
            end
        end
    end
end
