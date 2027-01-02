# An own `==`, `isequal`, `hash` or `iterate`, and the forms of a program that reach it: a call with a known or an open value, a part of an array and of a tuple, a weak
# reference, a function as a value, and a loop. `isequal` calls `==`, and `hash` asks whether a value has an equality of its own.
#
# After each edit of the own method, stock Julia says what each form gives, and the list of the blocked tests has exactly the forms that can reach an error.

load_helpers("InstanceUse", "LanguageRun", "NamedProgram", "NewServerUse", "ServerUse", "OwnMethodForms")

# The own `hash` gives each `Label` one hash, so each own equality keeps the rule that equal values have one hash.
const LABEL_HASH = "function Base.hash(value::Label, seed::UInt64)\n    return hash(1, seed)\nend\n"
const TYPES = """
    struct Label
        name::String
    end

    struct Other
        size::Int
    end

    struct Box{T}
        value::T
    end

    struct Holder
        value::Any
    end

    function find_items(value)::Union{Nothing,Vector{Any}}
        return Any[value]
    end

    function call_one(action, value)
        return action(value)
    end

    function call_two(action, value, other)
        return action(value, other)
    end

    function has_item(item, items::Vector{Any})
        for part in items
            if isequal(part, item)::Bool
                return true
            end
        end
        return false
    end
    """

# The forms by what they reach for two values of open types: `:equal` calls `==`, `:same` calls `isequal`, and `:hash` calls `hash`. `:half` and `:half_same` have one known value,
# and the names with `known` two of them. `==` of two weak references calls `isequal`.
const FORMS = [
    :equal => ["equal" => "value == other", "different" => "value != other", "array" => "Any[value] == Any[other]", "array_different" => "Any[value] != Any[other]",
               "tuple" => "(value, 1) == (other, 1)", "nested" => "Any[Any[value]] == Any[Any[other]]", "deep" => "[Any[value]] == [Any[other]]",
               "field" => "Holder(value).value == Holder(other).value", "value" => "call_two(==, value, other)::Bool", "value_different" => "call_two(!=, value, other)::Bool",
               "value_array" => "call_two(==, Any[value], Any[other])::Bool", "closure" => "((a, b) -> a == b)(value, other)::Bool",
               "union" => "find_items(value) == find_items(other)", "union_different" => "find_items(value) != find_items(other)"],
    :same => ["same" => "isequal(value, other)", "array_same" => "isequal(Any[value], Any[other])", "tuple_same" => "isequal((value, 1), (other, 1))",
              "nested_same" => "isequal(Any[(value, 1)], Any[(other, 1)])", "deep_same" => "isequal([Any[value]], [Any[other]])", "value_same" => "call_two(isequal, value, other)::Bool",
              "list_same" => "Any[isequal][1](value, other)::Bool", "closure_same" => "((a, b) -> isequal(a, b))(value, other)::Bool", "weak" => "WeakRef(value) == WeakRef(other)",
              "weak_same" => "isequal(WeakRef(value), WeakRef(other))", "item" => "has_item(value, Any[other])", "union_same" => "isequal(find_items(value), find_items(other))"],
    :hash => ["hash" => "hash(value) == hash(other)", "seed" => "hash(value, UInt64(1)) == hash(other, UInt64(1))", "array_hash" => "hash(Any[value]) == hash(Any[other])",
              "tuple_hash" => "hash((value, 1)) == hash((other, 1))", "nested_hash" => "hash(Any[(value, 1)]) == hash(Any[(other, 1)])", "deep_hash" => "hash([Any[value]]) == hash([Any[other]])",
              "deep_tuple" => "hash((Any[value], 2)) == hash((Any[other], 2))", "value_hash" => "call_one(hash, value)::UInt64 == call_one(hash, other)::UInt64",
              "list_hash" => "Any[hash][1](value)::UInt64 == Any[hash][1](other)::UInt64", "value_array_hash" => "call_one(hash, Any[value])::UInt64 == call_one(hash, Any[other])::UInt64",
              "closure_hash" => "(a -> hash(a))(value)::UInt64 == hash(other)", "weak_hash" => "hash(WeakRef(value)) == hash(WeakRef(other))",
              "union_hash" => "hash(find_items(value)) == hash(find_items(other))"],
    :half => ["half" => "value == Label(\"A\")"], :half_same => ["half_same" => "isequal(Label(\"a\"), other)"],
    :known => ["known" => "Label(\"a\") == Label(\"A\")", "known_array" => "[Label(\"a\")] == [Label(\"A\")]", "known_tuple" => "(Label(\"a\"), 1) == (Label(\"A\"), 1)"],
    :known_same => ["known_same" => "isequal(Label(\"a\"), Label(\"A\"))", "known_array_same" => "isequal([Label(\"a\")], [Label(\"A\")])"],
    :known_hash => ["known_hash" => "hash(Label(\"a\")) == hash(Label(\"A\"))", "known_array_hash" => "hash([Label(\"a\")]) == hash([Label(\"A\")])"],
    :box => ["box" => "Box(1) == Box(2)", "box_same" => "isequal(Box(1), Box(2))", "box_array" => "isequal([Box(1)], [Box(2)])"], :box_hash => ["box_hash" => "hash(Box(1)) == hash(Box(2))"],
    :free => ["field_hash" => "hash(Holder(value)) == hash(Holder(other))", "text" => "string(value)", "number" => "isequal(1, 1.0)", "number_hash" => "hash(1) == hash(1.0)"]]
const TABLE = FormTable(reduce(vcat, last.(FORMS)), "value, other", "Label(\"a\"), Label(\"A\")")

"The names of the forms of some kinds."
list_names(kinds) = [name for (kind, forms) in FORMS if kind in kinds for (name, _) in forms]
list_blocked(outcomes) = [test[6:end-2] for (test, outcome) in outcomes if outcome == "blocked"]

# `ending` stands after the parameters of the method: a written result type, or a type parameter.
make_equality(name, type, body, ending = "") = "function Base.:($name)(a::$type, b::$type)$ending\n    return $body\nend\n"
make_hash(type, body, ending = "") = "function Base.hash(a::$type, seed::UInt64)$ending\n    return $body\nend\n"

# For each function: the forms that reach the own method of `Label`, and those that have an error beside an own method for `Box{T}`: a type with an own equality needs its own `hash`.
const OWN_FUNCTIONS = [("==", [:equal, :same, :half, :half_same, :known, :known_same], [:box_hash]),
                       ("isequal", [:same, :half_same, :known_same], [:box_hash]), ("hash", [:hash, :known_hash], [])]

@testset "each form that reaches an own `$name` through the language" for (name, own_kinds, wrong_kinds) in OWN_FUNCTIONS
    make_own(type, field, ending = "") = name == "hash" ? make_hash(type, "hash(a.$field, seed)", ending) : make_equality(name, type, "a.$field == b.$field", ending)
    result = name == "hash" ? "::UInt64" : "::Bool"
    base = TYPES * make_own("Other", "size") * (name == "hash" ? "" : LABEL_HASH * make_hash("Other", "hash(a.size, seed)"))
    first_values = run_forms_in_julia(TABLE, base)
    with_new_server(mktempdir()) do send
        check_program(program) = check_forms(send, TABLE, program, first_values)
        first_outcomes, errors = check_program(base)
        @test isempty(errors) && all(==("passed"), values(first_outcomes))
        added = base * (name == "hash" ? LABEL_HASH : make_equality(name, "Label", "ncodeunits(a.name) == ncodeunits(b.name)"))
        outcomes, errors = check_program(added)
        @test isempty(errors) && count(==("failed"), values(outcomes)) >= 14
        @test isempty(last(check_program(base * make_own("Label", "name"))))
        # An error in the own method stands only there. It blocks the tests that can reach the method. A written result type hides the error from the types of the callers.
        for ending in ("", result), field in ("nme", "name.size")
            outcomes, errors = check_program(base * make_own("Label", field, ending))
            @test unique(error["slot"] for error in errors) == [name == "hash" ? "hash(Label, UInt64)" : "$name(Label, Label)"]
            @test issetequal(list_blocked(outcomes), list_names(own_kinds))
            @test isempty(last(check_program(base * make_own("Label", "name", ending))))
        end
        @test check_program(added)[1]["test_$(name == "hash" ? "hash" : "same")()"] == "failed"
        @test first(check_program(base)) == first_outcomes
        # The run process also selects a method with a type parameter for an open value.
        with_parameter = make_own("Box{T}", "value", "$result where {T}")
        for program in (base, added)
            outcomes, errors = check_program(program * with_parameter)
            @test issetequal(list_blocked(outcomes), list_names(wrong_kinds))
            @test issetequal([error["slot"] for error in errors], ["write_$form(Any, Any)" for form in list_names(wrong_kinds)])
            @test all(error -> contains(error["message"], "there is no method hash(Box{Int}, UInt64)"), errors)
        end
        # The value in a `Box` can be a `Box`, so an own `==` that compares it can call itself. A call of `isequal` or `hash` has a written result type.
        _, errors = check_program(base * make_own("Box{T}", "value", " where {T}"))
        circles = [error["slot"] for error in errors if contains(error["message"], "calls itself and has no written result type")]
        @test circles == (name == "==" ? ["==(Box{#1}, Box{#1})"] : [])
        @test first(check_program(base)) == first_outcomes
    end
end

# The values of functions that reach an own method for two values of open types. `a <= b` asks for `a < b` and for `a == b`.
const VALUES = ["==", "!=", "isequal", "hash", "<", ">", "<=", ">=", "isless"]
const REACHING_VALUES = ["==" => ["==", "!=", "isequal", "<=", ">="], "isequal" => ["isequal"], "hash" => ["hash"], "isless" => ["<", ">", "<=", ">=", "isless"]]

@testset "a request with a function as a value beside an own `$name$result` with an error" for (name, reaching) in REACHING_VALUES, result in ("", name == "hash" ? "::UInt64" : "::Bool")
    own = name == "hash" ? make_hash("Label", "hash(a.nme, seed)", result) : make_equality(name, "Label", "a.nme == b.nme", result)
    with_new_server(mktempdir()) do send
        send("set", "main"; input = TYPES * own * "function main()\n    return nothing\nend\n")
        @test first(send("start", "main", "work")) == 0
        for value in VALUES, request in ("action = $value", "Holder($value)")
            code, answer = send("evaluate", "work", request)
            @test value in reaching ? code == 1 && contains(answer, "the request can not run, because $name(Label, $(name == "hash" ? "UInt64" : "Label")) has an error") : code == 0
            # Each request has an instance without the values of the others.
            code == 0 && request == "action = $value" && send("evaluate", "work", "action = 1")
        end
    end
end

const LOOP_TYPES = """
    abstract type Walk end

    struct Steps <: Walk
        size::Int
    end

    struct Turns <: Walk
        size::Int
    end

    struct Bag{T} <: Walk
        items::Vector{T}
    end

    function add_open(walk::Walk)
        total = 0
        for item in walk
            total = 3 * total + item::Int
        end
        return total
    end

    function add_steps(walk::Steps)
        total = 0
        for item in walk
            total = 3 * total + item
        end
        return total
    end

    function add_turns(walk::Turns)
        total = 0
        for item in walk
            total = 3 * total + item
        end
        return total
    end

    function add_pairs(walk::Walk)
        total = 0
        for item in walk
            for other in walk
                total = 3 * total + (item::Int) * (other::Int)
            end
        end
        return total
    end

    function add_items(items::Vector{Any})
        total = 0
        for item in items
            if item isa Walk
                for part in item
                    total = 3 * total + part::Int
                end
            end
        end
        return total
    end

    function find_first(walk::Walk)
        for item in walk
            return item::Int
        end
        return 0
    end

    function call_one(action, value)
        return action(value)
    end

    function add_all(values...)
        total = 0
        for value in values
            total = 3 * total + value::Int
        end
        return total
    end

    function add_taken(items)
        first, second = items
        return add_all(first, second)
    end

    function add_taken_items(items)
        total = 0
        for (first, second) in Any[items, (2, 1), items]
            total = 3 * total + add_all(first, second)
        end
        return total
    end

    function add_passed(items)
        return add_all(items..., 1, items...)
    end

    function add_listed(items)
        return add_all(length(Any[items...]), length((items..., 1)))
    end
    """
const LOOP_FORMS = ["open" => "add_open(value)", "pairs" => "add_pairs(value)", "items" => "add_items(Any[value, 1, value])", "first" => "find_first(value)", "value" => "call_one(add_open, value)::Int",
                    "closure" => "(walk -> add_open(walk))(value)::Int", "call" => "(iterate(value)::Tuple{Int,Int})[1]", "next" => "(iterate(value, 1)::Tuple{Int,Int})[1]",
                    "known" => "add_steps(Steps(3))", "known_call" => "(iterate(Steps(3))::Tuple{Int,Int})[1]", "turns" => "add_turns(Turns(3))",
                    "taken" => "add_taken(value)", "taken_items" => "add_taken_items(value)", "passed" => "add_passed(value)", "listed" => "add_listed(value)", "number" => "1 + 1"]
const LOOP_TABLE = FormTable(LOOP_FORMS, "value::Walk", "Steps(3)")

"The first method of `iterate` for a type, whose first element is `first`, and the second one, which gives each next number times `factor`."
make_start(type, first, field = "size", result = "") = "function Base.iterate(walk::$type)$result\n    if walk.$field == 0\n        return nothing\n    end\n    return ($first, 1)\nend\n"
make_step(type, factor, field = "size", result = "") = "function Base.iterate(walk::$type, state::Int)$result\n    if state >= walk.$field\n        return nothing\n    end\n    return ((state + 1) * $factor, state + 1)\nend\n"
const BAG_METHODS = """
    function Base.iterate(bag::Bag{T}) where {T}
        if length(bag.items) == 0
            return nothing
        end
        return (bag.items[1], 1)
    end

    function Base.iterate(bag::Bag{T}, state::Int) where {T}
        if state >= length(bag.items)
            return nothing
        end
        return (bag.items[state + 1], state + 1)
    end
    """

@testset "each form that reaches an own `iterate`" begin
    base = LOOP_TYPES * make_start("Turns", 1) * make_step("Turns", 1)
    own = make_start("Steps", 1) * make_step("Steps", 1)
    first_values = run_forms_in_julia(LOOP_TABLE, base * own)
    open_forms = ["open", "pairs", "items", "first", "value", "closure", "taken", "taken_items", "passed", "listed"]
    with_new_server(mktempdir()) do send
        check_program(program) = check_forms(send, LOOP_TABLE, program, first_values)
        first_outcomes, errors = check_program(base * own)
        @test isempty(errors) && all(==("passed"), values(first_outcomes))
        outcomes, errors = check_program(base * make_start("Steps", 5) * make_step("Steps", 2))
        @test isempty(errors) && issetequal([test for (test, outcome) in outcomes if outcome == "passed"], ["test_turns()", "test_listed()", "test_number()"])
        # An error in one of the two methods blocks each loop that can reach it.
        for result in ("", "::Union{Nothing,Tuple{Int,Int}}")
            @test first(check_program(base * make_start("Steps", 1, "size", result) * make_step("Steps", 1, "size", result))) == first_outcomes
            outcomes, errors = check_program(base * make_start("Steps", 1, "sze", result) * make_step("Steps", 1, "size", result))
            @test [error["slot"] for error in errors] == ["iterate(Steps)"] && issetequal(list_blocked(outcomes), [open_forms; "call"; "known"; "known_call"])
            outcomes, errors = check_program(base * make_start("Steps", 1, "size", result) * make_step("Steps", 1, "sze", result))
            @test [error["slot"] for error in errors] == ["iterate(Steps, Int)"] && issetequal(list_blocked(outcomes), [open_forms; "next"; "known"])
        end
        @test first(check_program(base * own)) == first_outcomes
        # Without the second method, a loop over the known type has an error. A loop over an open value has another method that can fit.
        outcomes, errors = check_program(base * make_start("Steps", 1))
        @test [error["slot"] for error in errors] == ["add_steps(Steps)"] && list_blocked(outcomes) == ["known"]
        outcomes, errors = check_program(base * own * BAG_METHODS)
        @test isempty(errors) && outcomes == first_outcomes
        @test first(check_program(base * own)) == first_outcomes
    end
end

# The program has no `iterate` at first. An edit gives the first one, and another edit deletes it again.
@testset "an edit of the first own `iterate` changes `a, b = items` and `f(items...)`" begin
    forms = """
        struct Shelf
            size::Int
        end

        function hide(value)
            return Any[value][1]
        end

        function name_all(values...)
            return string(values)
        end

        function take_two(items)
            first, second = items
            return name_all(first, second)
        end

        function pass_all(items)
            return name_all(items...)
        end

        function test_take()
            return take_two(hide(Shelf(2))) == "(1, 2)"
        end

        function test_pass()
            return pass_all(hide(Shelf(2))) == "(1, 2)"
        end

        function test_array()
            return take_two(hide([3, 4])) == "(3, 4)" && pass_all(hide((5, 6))) == "(5, 6)"
        end
        """
    make_iterate(first) = "function Base.iterate(shelf::Shelf, state::Int = 0)\n    if state == shelf.size\n        return nothing\n    end\n    return (state + $first, state + 1)\nend\n"
    with_both_servers() do ask
        find_problems() = [problem["test"] => problem["outcome"] for problem in first(read_json_value(ask("test", "--all")))["problems"]]
        ask("set", "--whole", "--all"; input = "# group main.gl\n" * forms)
        without = sort(find_problems())
        @test without == ["test_pass()" => "stopped", "test_take()" => "stopped"]
        ask("set", "--all"; input = make_iterate(1))
        @test find_problems() == []
        ask("set", "--all"; input = make_iterate(2))
        @test sort(find_problems()) == ["test_pass()" => "failed", "test_take()" => "failed"]
        ask("set", "--all"; input = make_iterate(1))
        @test find_problems() == []
        ask("delete", "iterate(Shelf, Int)", "--all")
        @test sort(find_problems()) == without
    end
end

# The compiler makes no tree for a comparison when no value of the program can reach it, and the run process then compares each struct itself. So a value of the program must never come to such a
# code, also when its struct is newer than the code.
const COMPARED_NAMES = ["==", "!=", "<", "<=", ">", ">=", "isequal"]
const COMPARED_FORMS = ["open" => "first, second", "left" => "first, second::Int", "right" => "first::Int, second", "missing" => "first::Union{Missing,Int}, second::Union{Missing,Int}",
                        "nothing" => "first::Union{Nothing,Int}, second::Union{Nothing,Int}", "fault" => "first::Union{ErrorException,Int}, second::Union{ErrorException,Int}",
                        "half" => "first, second::Union{Nothing,Int}", "real" => "first::Union{Nothing,Real}, second::Union{Nothing,Real}"]
const COMPARISON_PROGRAM = """
    function hide(value)::Any
        return Any[value][1]
    end

    function catch_call(run)::String
        try
            return string(run())
        catch exception
            return string(typeof(exception))
        end
    end

    """ * join("function compare_$(form)_$index($parameters)\n    return $(name == "isequal" ? "isequal(first, second)" : "first $name second")\nend\n\n" for (form, parameters) in COMPARED_FORMS for (index, name) in enumerate(COMPARED_NAMES))

"The structs of the program with their own comparisons. `<` holds when the sizes do so for `sign`."
write_own_comparisons(sign) = """
    struct Label
        size::Int
    end

    struct Money <: Real
        size::Int
    end

    function Base.:(==)(first::Label, second::Label)
        return first.size % 10 == second.size % 10
    end

    function Base.:(==)(first::Label, second::Int)
        return first.size $sign second
    end

    function Base.:(==)(first::Int, second::Label)
        return first $sign second.size
    end

    function Base.isless(first::Label, second::Label)
        return first.size $sign second.size
    end

    function Base.isless(first::Label, second::Int)
        return first.size $sign second
    end

    function Base.isless(first::Int, second::Label)
        return first $sign second.size
    end

    function Base.:(==)(first::Money, second::Money)
        return first.size % 10 == second.size % 10
    end

    function Base.:<(first::Money, second::Money)
        return first.size $sign second.size
    end

    function Base.:<=(first::Money, second::Money)
        return first.size $sign second.size + 1
    end

    """

"A test for each form and for each pair of values of `pairs`, which makes all comparisons. Stock Julia says what they give."
function write_compared_tests(program, pairs, start)
    julia_module = define_in_julia(program)
    calls = ["string($(join(("catch_call(() -> compare_$(form)_$index(hide($first), hide($second)))" for index in eachindex(COMPARED_NAMES)), ", \" \", ")))" for (form, _) in COMPARED_FORMS for (first, second) in pairs]
    return join("function test_$(start)_$index()\n    return $call == $(repr(Base.invokelatest(Core.eval, julia_module, Meta.parse(call))))\nend\n\n" for (index, call) in enumerate(calls))
end

@testset "an own comparison of a struct that an edit adds wins in each code from before the edit" begin
    numbers = write_compared_tests(COMPARISON_PROGRAM, ["1" => "2", "2" => "2", "3" => "2"], "number")
    pairs = ["Label(1)" => "Label(11)", "Label(3)" => "Label(2)", "Label(1)" => "1", "2" => "Label(1)", "Money(1)" => "Money(11)", "Money(3)" => "Money(2)", "nothing" => "Label(1)"]
    with_both_servers() do ask
        find_problems() = [problem["test"] => problem["outcome"] for problem in first(read_json_value(ask("test", "--all")))["problems"]]
        ask("set", "--whole", "--all"; input = "# group main.gl\n" * COMPARISON_PROGRAM * numbers)
        @test find_problems() == []
        for sign in (">", "<")
            own = write_own_comparisons(sign)
            ask("set", "--whole", "--all"; input = "# group main.gl\n" * COMPARISON_PROGRAM * numbers * own * write_compared_tests(COMPARISON_PROGRAM * own, pairs, "own"))
            @test find_problems() == []
        end
        ask("set", "--whole", "--all"; input = "# group main.gl\n" * COMPARISON_PROGRAM * numbers)
        @test find_problems() == []
    end
end
